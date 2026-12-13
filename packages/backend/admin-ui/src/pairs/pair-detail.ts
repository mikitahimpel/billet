import { Command, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { FlagsTag, ListFlags, ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { Dialog } from "../ui/dialog.ts";
import { formatNumber } from "../ui/format.ts";
import { PageSection } from "../ui/section.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { SortHeader, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import {
  EventColumn,
  PairColumn,
  type PairFlagRow,
  pairFlagRows,
  reasonText,
  sortedEvents,
  startingPick,
  visiblePairFlags,
} from "./pair-rows.ts";
import type { PairDetail as Pair } from "@billet/contracts-admin-api/pairs";
import { AdminClient } from "../ui/admin-client.ts";
import { GetPair, type OverrideOutcome, sendOverride } from "./pairs-api.ts";

const Outcome = Schema.Union([
  Schema.TaggedStruct("Done", {}),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
type Outcome = typeof Outcome.Type;

export const PairDetailMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  ClickedColumn: { column: PairColumn },
  ClickedEventColumn: { column: EventColumn },
  PickedVariant: { key: Schema.String, variant: Schema.String },
  ClickedSet: { key: ExperimentKey, variant: VariantId },
  ClickedClear: { key: ExperimentKey },
  ClickedCancelClear: {},
  ClickedConfirmClear: {},
  CompletedOverride: {
    key: Schema.String,
    variant: Schema.NullOr(Schema.String),
    outcome: Outcome,
  },
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
  ClickedRetry: {},
});

export class SetPairOverride extends Command.Service<SetPairOverride>()("admin/SetPairOverride", {
  args: { pairId: PairId, key: ExperimentKey, variant: Schema.NullOr(VariantId) },
  success: PairDetailMessage,
  mode: "queue",
  // The pair's decisions and the audit log both change.
  invalidates: () => [FlagsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ pairId, key, variant }) =>
        sendOverride(pairId, key, variant).pipe(
          Effect.provideService(AdminClient, admin),
          Effect.map((outcome: OverrideOutcome) =>
            PairDetailMessage.CompletedOverride({ key, variant, outcome }),
          ),
        );
    }),
  );
}

const ToastTimer = Command.make("PairToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(PairDetailMessage.ExpiredToast({ id })),
);

const PairDetailDef = Html.component({
  name: "PairDetail",
  props: Schema.Struct({ pairId: PairId, now: Schema.Number }),
  model: Schema.Struct({
    query: Schema.String,
    column: PairColumn,
    direction: SortDirection,
    eventColumn: EventColumn,
    eventDirection: SortDirection,
    /** The variant each row's picker shows, once someone changed it. */
    picks: Schema.Record(Schema.String, Schema.String),
    clearing: Schema.NullOr(ExperimentKey),
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: PairDetailMessage,
  queries: {
    pair: { query: GetPair, args: ({ props }) => ({ pairId: props.pairId }) },
    flags: { query: ListFlags, args: () => ({}) },
  },
});

const failureText = (status: number) => {
  if (status === 403) return "Not authorised through Cloudflare Access.";
  if (status === 404) return "No such flag any more.";
  if (status === 0) return "The Worker did not answer. Nothing changed; try again.";
  return "The server couldn't read its data (D1 may be down). Try again in a minute.";
};

const toastOf = (key: string, variant: string | null, outcome: Outcome, id: number): Toast => {
  switch (outcome._tag) {
    case "Done":
      return {
        id,
        tone: "good",
        title:
          variant === null ? `Override cleared for ${key}` : `Override set: ${key} → ${variant}`,
        detail: "",
      };
    case "Refused":
      return { id, tone: "bad", title: `Couldn't change ${key}`, detail: outcome.message };
    case "Failed":
      return {
        id,
        tone: "bad",
        title: `Couldn't change ${key}`,
        detail: failureText(outcome.status),
      };
  }
};

const flipped = (direction: SortDirection): SortDirection =>
  direction === "ascending" ? "descending" : "ascending";

const COLUMNS: ReadonlyArray<{
  readonly column: PairColumn;
  readonly label: string;
  readonly optional?: true;
}> = [
  { column: "key", label: "Flag" },
  { column: "now", label: "Gets now" },
  { column: "stored", label: "Stored", optional: true },
  { column: "override", label: "Override", optional: true },
];

const changeCell = PairDetailDef.fragment((h, row: PairFlagRow, pick: string, busy: boolean) => {
  const flag = row.flag;
  if (flag === undefined) return h.td.class("faint").children("Not in the flag list");
  const variant = flag.variants.find((candidate) => candidate === pick) ?? flag.config.default;
  return h.td.children(
    h.div.class("inline-control").children(
      h.select
        .class("select")
        .attr("aria-label", `Override variant for ${row.key}`)
        .value(variant)
        .on("change", ({ value }) =>
          PairDetailMessage.PickedVariant({ key: row.key, variant: value }),
        )
        .children(flag.variants.map((v) => h.option.key(v).attr("value", v).children(v))),
      h.button
        .attr("type", "button")
        .class("button")
        .attr("aria-label", `Set override for ${row.key}`)
        .disabled(busy)
        .on("click", PairDetailMessage.ClickedSet({ key: flag.key, variant }))
        .children("Set"),
      row.override !== undefined &&
        h.button
          .attr("type", "button")
          .class("button", "ghost")
          .attr("aria-label", `Clear override for ${row.key}`)
          .disabled(busy)
          .on("click", PairDetailMessage.ClickedClear({ key: flag.key }))
          .children("Clear"),
    ),
  );
});

const flagRow = PairDetailDef.fragment((h, row: PairFlagRow, pick: string, busy: boolean) => {
  const { now } = h.props;
  return h.tr.key(row.key).children(
    h.td.children(
      h.a
        .class("mono")
        .attr(
          "href",
          AdminRoute.print(AdminRoute.Flag({ params: { key: row.key as ExperimentKey } })),
        )
        .children(row.key),
    ),
    h.td.children(
      row.decision?.variant != null
        ? h.strong.class("mono").children(row.decision.variant)
        : h.span.class("faint").children("not listed"),
      row.decision !== undefined &&
        h.span.class("cell-sub").children(reasonText(row.decision.reason)),
    ),
    h.td
      .class("optional")
      .children(
        row.assignment === undefined
          ? "—"
          : h.span.children(
              h.span.class("mono").children(row.assignment.variant),
              h.span
                .class("cell-sub")
                .attr("title", exactTime(row.assignment.assignedAt))
                .children(relativeTime(row.assignment.assignedAt, now)),
            ),
      ),
    h.td.class("optional").children(
      row.override === undefined
        ? "—"
        : h.span.children(
            Badge(h, { tone: "warn", text: row.override.variant }),
            h.span
              .class("cell-sub")
              .attr("title", exactTime(row.override.setAt))
              .children(`${row.override.setBy}, ${relativeTime(row.override.setAt, now)}`),
          ),
    ),
    changeCell(h, row, pick, busy),
  );
});

const facts = PairDetailDef.fragment((h, pair: Pair) =>
  h.dl
    .class("card", "facts")
    .children(
      h.div.children(h.dt.children("Pair id"), h.dd.class("mono").children(pair.pairId)),
      h.div.children(h.dt.children("Analytics hash"), h.dd.class("mono").children(pair.pairHash)),
      h.div.children(h.dt.children("Members"), h.dd.children(formatNumber(pair.members))),
      h.div.children(
        h.dt.children("Paired"),
        h.dd.children(
          pair.pairedAt === null
            ? "Not yet"
            : h.span
                .attr("title", exactTime(pair.pairedAt))
                .children(relativeTime(pair.pairedAt, h.props.now)),
        ),
      ),
    ),
);

export const PairDetail = PairDetailDef.make({
  init: () => ({
    query: "",
    column: "key",
    direction: "ascending",
    eventColumn: "count",
    eventDirection: "descending",
    picks: {},
    clearing: null,
    toast: null,
    toastCount: 0,
  }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    ClickedColumn: ($, { column }) =>
      $.evolve({
        column,
        direction: $.model.column === column ? flipped($.model.direction) : "ascending",
      }),
    ClickedEventColumn: ($, { column }) =>
      $.evolve({
        eventColumn: column,
        eventDirection:
          $.model.eventColumn === column
            ? flipped($.model.eventDirection)
            : column === "count"
              ? "descending"
              : "ascending",
      }),
    PickedVariant: ($, { key, variant }) =>
      $.evolve({ picks: (picks) => ({ ...picks, [key]: variant }) }),
    ClickedSet: ($, { key, variant }) =>
      $.run(SetPairOverride.make({ pairId: $.props.pairId, key, variant })),
    ClickedClear: ($, { key }) => $.evolve({ clearing: key }),
    ClickedCancelClear: ($) => $.evolve({ clearing: null }),
    ClickedConfirmClear: ($) =>
      $.model.clearing === null
        ? $.model
        : $.run(
            SetPairOverride.make({ pairId: $.props.pairId, key: $.model.clearing, variant: null }),
          ),
    CompletedOverride: ($, { key, variant, outcome }) => {
      const id = $.model.toastCount + 1;
      const { [key]: _done, ...picks } = $.model.picks;
      return $.evolve({
        clearing: null,
        picks: outcome._tag === "Done" ? picks : $.model.picks,
        toastCount: id,
        toast: toastOf(key, variant, outcome, id),
      }).run(ToastTimer.make({ id }));
    },
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, model) => {
    const { pair, flags } = h.queries;
    const retrying = h.isRunning(ReloadPanel);
    if (AsyncResult.isFailure(pair) || AsyncResult.isFailure(flags)) {
      return ErrorState(h, {
        status: failedStatus(pair, flags),
        what: "the pair",
        onRetry: PairDetailMessage.ClickedRetry(),
        retrying,
      });
    }
    if (!AsyncResult.isSuccess(pair) || !AsyncResult.isSuccess(flags)) {
      return h.div.class("stack").children(LoadingBlock(h, "Loading the pair"));
    }
    if (pair.value._tag === "Missing") {
      return EmptyState(h, {
        icon: "search",
        boxed: true,
        title: "No pair with that id",
        body: "Check the id and try again. Ids are case-sensitive.",
      });
    }
    const found = pair.value.pair;
    const busy = h.isRunning(SetPairOverride);
    const all = pairFlagRows(found, flags.value);
    const rows = visiblePairFlags(all, model);
    const events = sortedEvents(found.events, model.eventColumn, model.eventDirection);

    const flagTable = TableFrame(h).children(
      h.table.class("data", "pair-flags").children(
        h.caption.class("visually-hidden").children("Decisions, assignments and overrides"),
        h.thead.children(
          h.tr.children(
            COLUMNS.map(({ column, label, optional }) =>
              SortHeader(h, {
                label,
                sorted: model.column === column ? model.direction : null,
                optional: optional === true,
                onClick: PairDetailMessage.ClickedColumn({ column }),
              }).key(column),
            ),
            h.th.attr("scope", "col").children("Change"),
          ),
        ),
        h.tbody.children(
          rows.map((row) => flagRow(h, row, model.picks[row.key] ?? startingPick(row), busy)),
        ),
      ),
      all.length === 0 && EmptyState(h, { icon: "flag", title: "No flags defined" }),
      all.length > 0 &&
        rows.length === 0 &&
        EmptyState(h, {
          icon: "search",
          title: "Nothing matches",
          body: "Try another word, or clear the search.",
        }),
    );

    const eventTable =
      events.length === 0
        ? EmptyState(h, {
            icon: "inbox",
            boxed: true,
            title: "No events",
            body: "Nothing recorded for this pair.",
          })
        : TableFrame(h).children(
            h.table.class("data").children(
              h.caption.class("visually-hidden").children("Event counts"),
              h.thead.children(
                h.tr.children(
                  SortHeader(h, {
                    label: "Event",
                    sorted: model.eventColumn === "name" ? model.eventDirection : null,
                    onClick: PairDetailMessage.ClickedEventColumn({ column: "name" }),
                  }),
                  SortHeader(h, {
                    label: "Count",
                    numeric: true,
                    sorted: model.eventColumn === "count" ? model.eventDirection : null,
                    onClick: PairDetailMessage.ClickedEventColumn({ column: "count" }),
                  }),
                ),
              ),
              h.tbody.children(
                events.map((event) =>
                  h.tr
                    .key(event.name)
                    .children(
                      h.td.class("mono").children(event.name),
                      h.td.class("num").children(formatNumber(event.count)),
                    ),
                ),
              ),
            ),
          );

    return h.div.children(
      facts(h, found),
      PageSection(h, {
        title: "Flags and experiments for this pair",
        description: "Overrides are for testing on your own phones.",
        children: [
          h.div.class("toolbar").children(
            h.div.class("search").children(
              h.input
                .class("input")
                .attr("type", "search")
                .attr("aria-label", "Search flags")
                .attr("placeholder", "Search flags")
                .value(model.query)
                .on("input", ({ value }) => PairDetailMessage.UpdatedQuery({ value })),
            ),
            h.span
              .class("count")
              .attr("aria-live", "polite")
              .children(
                rows.length === all.length
                  ? `${all.length} flags`
                  : `${rows.length} of ${all.length}`,
              ),
          ),
          flagTable,
        ],
      }),
      PageSection(h, {
        title: "Events",
        description: "All time, from D1.",
        children: [eventTable],
      }),
      Dialog(h, {
        open: model.clearing !== null,
        title: `Clear the override for ${model.clearing ?? ""}?`,
        description: "This pair goes back to what the rules give it.",
        onCancel: PairDetailMessage.ClickedCancelClear(),
        body: [],
        footer: [
          h.button
            .attr("type", "button")
            .class("button")
            .on("click", PairDetailMessage.ClickedCancelClear())
            .children("Cancel"),
          h.button
            .attr("type", "button")
            .class("button", "danger")
            .disabled(busy)
            .on("click", PairDetailMessage.ClickedConfirmClear())
            .children("Clear override"),
        ],
      }),
      ToastRegion(h, { toast: model.toast, onDismiss: PairDetailMessage.ClickedDismissToast() }),
    );
  },
});
