import { Command, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Effect, Schema } from "effect";
import { ReloadPanel } from "../flags/flags-api.ts";
import { writeFailureText } from "../ui/admin-http.ts";
import { Badge } from "../ui/badge.ts";
import { Dialog } from "../ui/dialog.ts";
import { Banner } from "../ui/field.ts";
import { TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { FlowDetail } from "@billet/contracts-admin-api/flows";
import { AdminClient } from "../ui/admin-client.ts";
import { FlowsTag, FlowWriteOutcome, rollbackFlow, setLive } from "./flows-api.ts";
import { checkVariants, evenSplit, liveText } from "./flows-list.ts";
import { LiveVariant } from "@billet/contracts-flows/live-variants";

const VariantRow = Schema.Struct({ version: Schema.Int, weight: Schema.String });

/** Showing the versions, confirming a rollback, or editing the split. */
const PanelStage = Schema.Union([
  Schema.TaggedStruct("Viewing", { notice: Schema.NullOr(Schema.String) }),
  Schema.TaggedStruct("ConfirmingRollback", { version: Schema.Int }),
  Schema.TaggedStruct("Splitting", { rows: Schema.Array(VariantRow) }),
]);
type PanelStage = typeof PanelStage.Type;

export const LivePanelMessage = UiSchema.TaggedEnum({
  ClickedRollback: { version: Schema.Int },
  ClickedConfirmRollback: {},
  ClickedSplit: {},
  ToggledVersion: { version: Schema.Int, checked: Schema.Boolean },
  UpdatedWeight: { version: Schema.Int, value: Schema.String },
  ClickedSaveSplit: {},
  ClickedCancel: {},
  CompletedWrite: { outcome: FlowWriteOutcome },
});

export class ChangeLive extends Command.Service<ChangeLive>()("admin/ChangeLive", {
  args: {
    slug: Schema.String,
    expectedRevision: Schema.Int,
    /** A rollback to one version, or a split. */
    rollback: Schema.NullOr(Schema.Int),
    live: Schema.Array(LiveVariant),
  },
  success: LivePanelMessage,
  mode: "switch",
  invalidates: () => [FlowsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ slug, expectedRevision, rollback, live }) =>
        (rollback === null
          ? setLive(slug, live, expectedRevision)
          : rollbackFlow(slug, rollback, expectedRevision)
        ).pipe(
          Effect.map((outcome) => LivePanelMessage.CompletedWrite({ outcome })),
          Effect.provideService(AdminClient, admin),
        );
    }),
  );
}

const LivePanelDef = Html.component({
  name: "LivePanel",
  props: Schema.Struct({ detail: FlowDetail, now: Schema.Number }),
  model: Schema.Struct({ stage: PanelStage }),
  message: LivePanelMessage,
});

const viewing: PanelStage = { _tag: "Viewing", notice: null };

const noticeOf = (outcome: FlowWriteOutcome): string | null => {
  switch (outcome._tag) {
    case "Done":
      return null;
    case "Conflict":
      return "Someone else changed this flow; the page has the latest now. Try again.";
    case "Exists":
      return writeFailureText(409);
    case "Refused":
      return outcome.message;
    case "Problems":
      return "The Worker refused it.";
    case "Failed":
      return writeFailureText(outcome.status);
  }
};

const weightOf = (live: ReadonlyArray<LiveVariant> | null, version: number) =>
  live?.find((variant) => variant.version === version)?.weight;

export const LivePanel = LivePanelDef.make({
  init: () => ({ stage: viewing }),
  update: {
    ClickedRollback: ($, { version }) =>
      $.evolve({ stage: { _tag: "ConfirmingRollback", version } }),
    ClickedConfirmRollback: ($) => {
      const { stage } = $.model;
      if (stage._tag !== "ConfirmingRollback") return $.model;
      const { flow } = $.props.detail;
      return $.run(
        ChangeLive.make({
          slug: flow.slug,
          expectedRevision: flow.revision,
          rollback: stage.version,
          live: [],
        }),
      );
    },
    ClickedSplit: ($) => {
      const live = $.props.detail.flow.live ?? [];
      const rows = live.map(({ version, weight }) => ({ version, weight: String(weight) }));
      return $.evolve({ stage: { _tag: "Splitting", rows } });
    },
    ToggledVersion: ($, { version, checked }) => {
      const { stage } = $.model;
      if (stage._tag !== "Splitting") return $.model;
      const versions = checked
        ? [...stage.rows.map((row) => row.version), version].toSorted((a, b) => a - b)
        : stage.rows.map((row) => row.version).filter((kept) => kept !== version);
      return $.evolve({ stage: { _tag: "Splitting", rows: evenSplit(versions) } });
    },
    UpdatedWeight: ($, { version, value }) => {
      const { stage } = $.model;
      if (stage._tag !== "Splitting") return $.model;
      const rows = stage.rows.map((row) =>
        row.version === version ? { ...row, weight: value } : row,
      );
      return $.evolve({ stage: { _tag: "Splitting", rows } });
    },
    ClickedSaveSplit: ($) => {
      const { stage } = $.model;
      if (stage._tag !== "Splitting") return $.model;
      const checked = checkVariants(stage.rows);
      if (checked._tag === "Invalid") return $.model;
      const { flow } = $.props.detail;
      return $.run(
        ChangeLive.make({
          slug: flow.slug,
          expectedRevision: flow.revision,
          rollback: null,
          live: checked.live,
        }),
      );
    },
    ClickedCancel: ($) => $.evolve({ stage: viewing }),
    CompletedWrite: ($, { outcome }) => {
      const next = $.evolve({ stage: { _tag: "Viewing", notice: noticeOf(outcome) } });
      return outcome._tag === "Conflict" ? next.run(ReloadPanel.make()) : next;
    },
  },
  view: (h, { stage }) => {
    const { detail, now } = h.props;
    const { flow, versions } = detail;
    const published = versions.filter(({ status }) => status === "published");
    const busy = h.isRunning(ChangeLive);
    const split = stage._tag === "Splitting" ? checkVariants(stage.rows) : null;

    const table = TableFrame(h).children(
      h.table.class("data").children(
        h.caption.class("visually-hidden").children("Versions of this flow, newest first"),
        h.thead.children(
          h.tr.children(
            h.th.attr("scope", "col").children("Version"),
            h.th.attr("scope", "col").children("State"),
            h.th.attr("scope", "col").class("optional").children("Saved"),
            h.th.attr("scope", "col").children(stage._tag === "Splitting" ? "Weight" : ""),
          ),
        ),
        h.tbody.children(
          versions.map((row) => {
            const weight = weightOf(flow.live, row.version);
            const inSplit =
              stage._tag === "Splitting"
                ? stage.rows.find((draft) => draft.version === row.version)
                : undefined;
            const action = (() => {
              if (row.status !== "published") return h.span.class("faint").children("—");
              if (stage._tag === "Splitting") {
                return h.span.class("split-cell").children(
                  h.input
                    .attrs({
                      type: "checkbox",
                      "aria-label": `Show v${row.version} to visitors`,
                    })
                    .checked(inSplit !== undefined)
                    .on("change", ({ checked }) =>
                      LivePanelMessage.ToggledVersion({ version: row.version, checked }),
                    ),
                  inSplit !== undefined &&
                    h.input
                      .class("input", "weight")
                      .attrs({
                        type: "text",
                        inputmode: "numeric",
                        "aria-label": `Percent of visitors on v${row.version}`,
                      })
                      .value(inSplit.weight)
                      .on("input", ({ value }) =>
                        LivePanelMessage.UpdatedWeight({ version: row.version, value }),
                      ),
                  inSplit !== undefined && h.span.class("faint").children("%"),
                );
              }
              if (weight === 100) return h.span.class("faint").children("Every visitor");
              return h.button
                .attr("type", "button")
                .class("button", "small")
                .disabled(busy)
                .on("click", LivePanelMessage.ClickedRollback({ version: row.version }))
                .children(
                  flow.live === null ? `Make v${row.version} live` : `Roll back to v${row.version}`,
                );
            })();
            return h.tr
              .key(String(row.version))
              .children(
                h.td.class("mono").children(`v${row.version}`),
                h.td.children(
                  row.status === "draft"
                    ? Badge(h, { tone: "warn", text: "draft" })
                    : weight !== undefined
                      ? Badge(h, { tone: "good", text: `live ${weight}%`, dot: true })
                      : Badge(h, { tone: "neutral", text: "published" }).class("outline"),
                ),
                h.td
                  .class("optional")
                  .children(
                    h.span
                      .attr("title", exactTime(row.savedAt))
                      .children(relativeTime(row.savedAt, now)),
                    h.span.class("cell-sub").children(`by ${row.savedBy}`),
                  ),
                h.td.children(action),
              );
          }),
        ),
      ),
    );

    const rollbackTo = stage._tag === "ConfirmingRollback" ? stage.version : null;

    return h.div.children(
      stage._tag === "Viewing" &&
        stage.notice !== null &&
        Banner(h, { tone: "bad", children: [stage.notice] }),
      h.p.children(`Live: ${liveText(flow.live)}.`),
      table,
      stage._tag === "Splitting"
        ? h.div.class("save-bar", "dirty").children(
            split?._tag === "Invalid"
              ? h.span.class("field-problem").children(split.message)
              : h.span.class("faint").children("Each visitor keeps the version drawn first."),
            h.div.class("actions").children(
              h.button
                .attr("type", "button")
                .class("button")
                .on("click", LivePanelMessage.ClickedCancel())
                .children("Cancel"),
              h.button
                .attr("type", "button")
                .class("button", "primary")
                .disabled(busy || split?._tag !== "Valid")
                .on("click", LivePanelMessage.ClickedSaveSplit())
                .children("Save split"),
            ),
          )
        : h.div.class("actions").children(
            h.button
              .attr("type", "button")
              .class("button")
              .disabled(busy || published.length < 2)
              .attr("title", published.length < 2 ? "A split needs two published versions" : "")
              .on("click", LivePanelMessage.ClickedSplit())
              .children("Split visitors between versions"),
          ),
      Dialog(h, {
        open: rollbackTo !== null,
        title: `Make v${rollbackTo ?? 0} the only live version?`,
        description:
          "Every new visitor gets it; a run under way keeps its version. Nothing is deleted.",
        onCancel: LivePanelMessage.ClickedCancel(),
        body: [h.p.children(`Live now: ${liveText(flow.live)}. After: v${rollbackTo ?? 0} 100%.`)],
        footer: [
          h.button
            .attr("type", "button")
            .class("button")
            .on("click", LivePanelMessage.ClickedCancel())
            .children("Cancel"),
          h.button
            .attr("type", "button")
            .class("button", "primary")
            .disabled(busy)
            .on("click", LivePanelMessage.ClickedConfirmRollback())
            .children(busy ? "Saving…" : `Make v${rollbackTo ?? 0} live`),
        ],
      }),
    );
  },
});
