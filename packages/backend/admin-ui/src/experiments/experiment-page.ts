import { Command, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { FlagHistoryList } from "../flags/flag-history.ts";
import { splitShares, stateOf } from "../flags/flag-list.ts";
import { FlagHistory, FlagsTag, ReloadPanel } from "../flags/flags-api.ts";
import { toneOf } from "../flags/flags-page.ts";
import { AdminRoute } from "../routes.ts";
import { Badge, type Tone } from "../ui/badge.ts";
import { IntervalBar } from "../ui/chart.ts";
import { Dialog } from "../ui/dialog.ts";
import { Banner } from "../ui/field.ts";
import { PageSection } from "../ui/section.ts";
import { formatDuration, formatInterval, formatNumber, formatPercent } from "../ui/format.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import { writeFailureText } from "../ui/admin-http.ts";
import {
  ACTIONS,
  actionsOf,
  forestAxis,
  formatMetric,
  formatMetricDiff,
  verdictLines,
} from "./experiment-list.ts";
import type {
  ExperimentItem,
  ExperimentMetric,
  ExperimentResults as Results,
  VariantMetric,
  Verdict,
} from "@billet/contracts-admin-api/experiments";
import { AdminClient } from "../ui/admin-client.ts";
import {
  type ActionOutcome,
  ExperimentAction,
  ListExperiments,
  postExperimentAction,
} from "./experiments-api.ts";

type Change = NonNullable<VariantMetric["change"]>;
type VerdictKind = Verdict["kind"];
import { pageTitle } from "../ui/page-title.ts";

const Outcome = Schema.Union([
  Schema.TaggedStruct("Done", {}),
  Schema.TaggedStruct("Conflict", {}),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
type Outcome = typeof Outcome.Type;

/** The action waiting for its confirmation, with the version the page showed when it was asked. */
const Pending = Schema.Struct({ action: ExperimentAction, expectedVersion: Schema.Int });

export const ExperimentPageMessage = UiSchema.TaggedEnum({
  ClickedAction: { action: ExperimentAction, expectedVersion: Schema.Int },
  ClickedCancelAction: {},
  ClickedConfirmAction: {},
  CompletedAction: { action: ExperimentAction, outcome: Outcome },
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
  ClickedRetry: {},
});

export class RunExperimentAction extends Command.Service<RunExperimentAction>()(
  "admin/RunExperimentAction",
  {
    args: { key: ExperimentKey, action: ExperimentAction, expectedVersion: Schema.Int },
    success: ExperimentPageMessage,
    mode: "switch",
    // Every outcome refetches, so a conflict shows the latest state to act on.
    invalidates: () => [FlagsTag],
  },
) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ key, action, expectedVersion }) =>
        postExperimentAction(key, action, expectedVersion).pipe(
          Effect.provideService(AdminClient, admin),
          Effect.map((outcome: ActionOutcome) =>
            ExperimentPageMessage.CompletedAction({ action, outcome }),
          ),
        );
    }),
  );
}

const ToastTimer = Command.make("ExperimentToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(ExperimentPageMessage.ExpiredToast({ id })),
);

const ExperimentPageDef = Html.component({
  name: "ExperimentPage",
  props: Schema.Struct({ experimentKey: ExperimentKey, now: Schema.Number }),
  model: Schema.Struct({
    confirming: Schema.NullOr(Pending),
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: ExperimentPageMessage,
  queries: {
    experiments: { query: ListExperiments, args: () => ({}) },
    history: { query: FlagHistory, args: ({ props }) => ({ key: props.experimentKey }) },
  },
});

const HTTP_NOT_FOUND = 404;

const failureText = (status: number) =>
  status === HTTP_NOT_FOUND ? "No such experiment any more." : writeFailureText(status);

const VERDICT_TONES: Readonly<Record<VerdictKind, "info" | "warn" | "good">> = {
  "no-data": "info",
  overlap: "warn",
  ahead: "good",
};

const CHANGE_TONES: Readonly<Record<Change, Tone>> = {
  better: "good",
  worse: "bad",
  unclear: "neutral",
};

/** Every variant's north star on one shared axis: the dot is the estimate, the bar its 95%
 * interval, scaled so the highest interval nearly fills the row. */
const forest = ExperimentPageDef.fragment((h, results: Results, leader: string | null) => {
  const highest = Math.max(0, ...results.variants.map((v) => v.northStar.interval?.high ?? 0));
  const axis = forestAxis(highest);
  const scaled = (share: number) => share / axis.top;
  return h.div
    .class("card", "forest")
    .attr("role", "group")
    .attr("aria-label", "North star by variant")
    .children(
      h.ol.children(
        results.variants.map((variant) => {
          const { northStar } = variant;
          const value =
            northStar.of === 0
              ? "no pairs at day 7"
              : `${formatPercent(northStar.share ?? null)} · ${formatInterval(northStar.interval ?? null)}`;
          return h.li
            .key(variant.variant)
            .class(variant.variant === leader && "leader")
            .children(
              h.span.class("mono", "forest-name").children(variant.variant),
              northStar.share !== undefined
                ? IntervalBar(h, {
                    // Without an interval the share still gets its dot, on a bar of no width.
                    low: scaled(northStar.interval?.low ?? northStar.share),
                    high: scaled(northStar.interval?.high ?? northStar.share),
                    point: scaled(northStar.share),
                    label:
                      northStar.interval === undefined
                        ? `${variant.variant}: ${formatPercent(northStar.share)}`
                        : `${variant.variant}: ${formatPercent(northStar.share)}, 95% ${formatInterval(northStar.interval)}`,
                  })
                : h.span.class("forest-empty").attr("aria-hidden", "true"),
              h.span.class("num", "forest-value").children(value),
            );
        }),
      ),
      h.div.class("forest-axis").children(
        h.span.class("forest-name").attr("aria-hidden", "true"),
        h.svg.attr("aria-hidden", "true").children(
          axis.ticks.map((tick, index) =>
            h.svgText
              .key(String(tick))
              .attrs({
                x: `${Math.round((tick / axis.top) * 100)}%`,
                y: "12",
                "text-anchor":
                  index === 0 ? "start" : index === axis.ticks.length - 1 ? "end" : "middle",
              })
              .children(formatPercent(tick, 0)),
          ),
        ),
      ),
    );
});

const metricCell = ExperimentPageDef.fragment(
  (h, metric: ExperimentMetric, variant: VariantMetric, baseline: string | null) => {
    if (metric.status === "waiting") return h.td.class("faint").children("—");
    const { estimate, vsBaseline, change } = variant;
    if (estimate === null) {
      return h.td
        .class("faint")
        .children("too few", h.span.class("cell-sub").children(`${variant.pairs} pairs`));
    }
    return h.td.children(
      h.strong.children(formatMetric(metric.unit, estimate.value)),
      h.span
        .class("cell-sub")
        .children(
          `95% ${formatMetric(metric.unit, estimate.low)}–${formatMetric(metric.unit, estimate.high)} · ${variant.pairs} pairs`,
        ),
      vsBaseline !== null &&
        change !== null &&
        h.span.class("cell-sub", "metric-diff").children(
          Badge(h, {
            tone: CHANGE_TONES[change],
            text: change === "unclear" ? "no clear change" : change,
          }).class(change === "unclear" && "outline"),
          ` ${formatMetricDiff(metric.unit, vsBaseline.value)} vs ${baseline ?? "the default"} (95% ${formatMetricDiff(metric.unit, vsBaseline.low)} to ${formatMetricDiff(metric.unit, vsBaseline.high)})`,
        ),
    );
  },
);

const moreMetrics = ExperimentPageDef.fragment((h, results: Results) => {
  const variants = results.metrics[0]?.variants.map((v) => v.variant) ?? [];
  const baseline = results.baseline;
  return PageSection(h, {
    title: "Secondary and guardrail metrics",
    description: `Over each pair's first week, pairs at least 7 days old. Differences are against ${baseline ?? "the default"}, the default. Under 5 pairs: too few.`,
    children: [
      h.div.class("stack").children(
        results.warnings.length > 0
          ? results.warnings.map((warning) =>
              Banner(h, {
                tone: "bad",
                children: [h.strong.children("Guardrail worse"), h.p.children(warning.text)],
              }).key(`${warning.metric}-${warning.variant}`),
            )
          : Banner(h, {
              tone: "good",
              children: [
                h.strong.children("No guardrail is worse"),
                h.p.children(
                  "Every guardrail's interval of change still includes no change, or better.",
                ),
              ],
            }),
      ),
      h.div.class("table-wrap").children(
        h.table.class("data", "metrics").children(
          h.caption.class("visually-hidden").children("Secondary and guardrail metrics by variant"),
          h.thead.children(
            h.tr.children(
              h.th.attr("scope", "col").children("Metric"),
              variants.map((variant) =>
                h.th
                  .key(variant)
                  .attr("scope", "col")
                  .children(variant === baseline ? `${variant} (baseline)` : variant),
              ),
            ),
          ),
          h.tbody.children(
            results.metrics.map((metric) =>
              h.tr.key(metric.id).children(
                h.th.attr("scope", "row").children(
                  h.span.class("metric-name").children(
                    metric.label,
                    Badge(h, {
                      tone: metric.role === "guardrail" ? "warn" : "neutral",
                      text: metric.role,
                    }).class("outline"),
                  ),
                  h.span
                    .class("cell-sub")
                    .children(
                      metric.status === "waiting"
                        ? `Waiting for ${metric.waitingFor ?? "data"}`
                        : metric.description,
                    ),
                ),
                metric.variants.map((variant) =>
                  metricCell(h, metric, variant, baseline).key(variant.variant),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  });
});

const variantCards = ExperimentPageDef.fragment(
  (h, item: ExperimentItem, leader: string | null) => {
    const shares = splitShares(item.config.weights);
    return h.div.class("variant-grid").children(
      item.variants.map((id) => {
        const report = item.results?.variants.find((v) => v.variant === id);
        const tag =
          id === leader
            ? Badge(h, { tone: "good", text: "ahead", dot: true })
            : id === item.config.default
              ? Badge(h, { tone: "neutral", text: "default" }).class("outline")
              : null;
        return h.article
          .key(id)
          .class("card", "variant", id === leader && "leader")
          .children(
            h.h3.children(h.span.class("mono").children(id), tag),
            h.dl.children(
              h.div.children(
                h.dt.children("Split"),
                h.dd.children(formatPercent(shares[id] ?? 0, 0)),
              ),
              h.div.children(
                h.dt.children("Pairs"),
                h.dd.children(formatNumber(report?.pairs ?? 0)),
              ),
              h.div.children(
                h.dt.children("North star"),
                h.dd.children(
                  report === undefined ? "—" : formatPercent(report.northStar.share ?? null),
                  report !== undefined &&
                    h.span
                      .class("cell-sub")
                      .children(
                        report.northStar.of === 0
                          ? "no pairs at day 7"
                          : `95% ${formatInterval(report.northStar.interval ?? null)} · ${report.northStar.count} of ${report.northStar.of}`,
                      ),
                ),
              ),
              h.div.children(
                h.dt.children("Median to first note"),
                h.dd.children(formatDuration(report?.medianToFirstNote ?? null)),
              ),
            ),
          );
      }),
    );
  },
);

const meta = ExperimentPageDef.fragment((h, item: ExperimentItem) =>
  h.p
    .class("meta")
    .children(
      h.span.children("Exposure ", h.strong.children(`${formatNumber(item.config.exposure)}%`)),
      h.span.children("Default ", h.strong.class("mono").children(item.config.default)),
      h.span.children(
        "Version ",
        h.strong.children(item.version === 0 ? "never edited" : `v${item.version}`),
      ),
      h.span.children(
        "Changed ",
        item.updatedAt === null
          ? "never"
          : h.time
              .attr("datetime", new Date(item.updatedAt).toISOString())
              .attr("title", exactTime(item.updatedAt))
              .children(relativeTime(item.updatedAt, h.props.now)),
        item.updatedBy !== null && ` by ${item.updatedBy}`,
      ),
      h.a
        .attr("href", AdminRoute.print(AdminRoute.Flag({ params: { key: item.key } })))
        .children("Edit configuration →"),
    ),
);

const actionButton = ExperimentPageDef.fragment(
  (h, action: ExperimentAction, version: number, busy: boolean) =>
    h.button
      .key(action)
      .attr("type", "button")
      .class(
        "button",
        ACTIONS[action].tone === "primary" && "primary",
        ACTIONS[action].tone === "danger" && "danger",
      )
      .disabled(busy)
      .on("click", ExperimentPageMessage.ClickedAction({ action, expectedVersion: version }))
      .children(ACTIONS[action].label),
);

const confirmDialog = ExperimentPageDef.fragment(
  (h, item: ExperimentItem, action: ExperimentAction | null, busy: boolean) => {
    const copy = action === null ? null : ACTIONS[action];
    const destructive = action === "kill" || action === "stop";
    return Dialog(h, {
      open: action !== null,
      title: copy === null ? "" : `${copy.label} ${item.key}?`,
      description: copy?.body ?? "",
      onCancel: ExperimentPageMessage.ClickedCancelAction(),
      body: [],
      footer: [
        h.button
          .attr("type", "button")
          .class("button")
          .on("click", ExperimentPageMessage.ClickedCancelAction())
          .children("Cancel"),
        copy !== null &&
          h.button
            .attr("type", "button")
            .class("button", destructive ? "danger" : "primary")
            .disabled(busy)
            .on("click", ExperimentPageMessage.ClickedConfirmAction())
            .children(
              busy && h.span.class("spinner").attr("aria-hidden", "true"),
              `${copy.label} ${item.kind}`,
            ),
      ],
    });
  },
);

const toastOf = (key: string, action: ExperimentAction, outcome: Outcome, id: number): Toast => {
  switch (outcome._tag) {
    case "Done":
      return { id, tone: "good", title: `${key} ${ACTIONS[action].done}`, detail: "" };
    case "Conflict":
      return {
        id,
        tone: "warn",
        title: `Someone else changed ${key}`,
        detail: "Showing the latest; check it and try again.",
      };
    case "Failed":
      return {
        id,
        tone: "bad",
        title: `Couldn't ${action} ${key}`,
        detail: failureText(outcome.status),
      };
  }
};

export const ExperimentPage = ExperimentPageDef.make({
  init: () => ({ confirming: null, toast: null, toastCount: 0 }),
  update: {
    ClickedAction: ($, pending) => $.evolve({ confirming: pending }),
    ClickedCancelAction: ($) => $.evolve({ confirming: null }),
    ClickedConfirmAction: ($) =>
      $.model.confirming === null
        ? $.model
        : $.run(
            RunExperimentAction.make({
              key: $.props.experimentKey,
              action: $.model.confirming.action,
              expectedVersion: $.model.confirming.expectedVersion,
            }),
          ),
    CompletedAction: ($, { action, outcome }) => {
      const id = $.model.toastCount + 1;
      return $.evolve({
        confirming: null,
        toastCount: id,
        toast: toastOf($.props.experimentKey, action, outcome, id),
      }).run(ToastTimer.make({ id }));
    },
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, { confirming, toast }) => {
    const { experiments, history } = h.queries;
    const retrying = h.isRunning(ReloadPanel);
    if (AsyncResult.isFailure(experiments)) {
      return ErrorState(h, {
        status: failedStatus(experiments),
        what: "the experiment",
        onRetry: ExperimentPageMessage.ClickedRetry(),
        retrying,
      });
    }
    if (!AsyncResult.isSuccess(experiments)) {
      return h.div
        .class("stack")
        .children(LoadingBlock(h, "Loading the experiment"), LoadingBlock(h, "Loading results"));
    }
    const item = experiments.value.find((candidate) => candidate.key === h.props.experimentKey);
    if (item === undefined) {
      return EmptyState(h, {
        icon: "flag",
        boxed: true,
        title: "No such experiment",
        body: "It may have been removed from the code.",
        actions: [
          h.a
            .class("button")
            .attr("href", AdminRoute.print(AdminRoute.Experiments()))
            .children("All experiments"),
        ],
      });
    }
    const busy = h.isRunning(RunExperimentAction);
    const state = stateOf(item.config);
    const results = item.results;
    const verdict = results?.verdict ?? null;
    const leader = verdict?.kind === "ahead" ? verdict.leader : null;
    const lines = verdict === null ? null : verdictLines(verdict);

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children(
              h.span.class("mono").children(item.key),
              Badge(h, { tone: toneOf(state.tone), text: state.text, dot: state.tone !== "muted" }),
            ),
            item.config.description !== "" && h.p.children(item.config.description),
          ),
          h.div
            .class("actions")
            .children(
              actionsOf(item.config).map((action) => actionButton(h, action, item.version, busy)),
            ),
        ),
      meta(h, item),
      PageSection(h, {
        title: "Result",
        description: "North star: both partners sent a note on day 7",
        children: [
          verdict === null || lines === null
            ? Banner(h, {
                tone: "info",
                children: [
                  h.strong.children("Not enough data yet"),
                  h.p.children("No pair has been assigned to this experiment."),
                ],
              })
            : Banner(h, {
                tone: VERDICT_TONES[verdict.kind],
                children: [
                  h.strong.children(lines.title),
                  lines.body !== "" && h.p.children(lines.body),
                ],
              }),
          results !== null && results.variants.length > 0 && forest(h, results, leader),
        ],
      }),
      results !== null && results.metrics.length > 0 && moreMetrics(h, results),
      PageSection(h, { title: "Variants", children: [variantCards(h, item, leader)] }),
      PageSection(h, {
        title: "History",
        children: [
          AsyncResult.isSuccess(history)
            ? FlagHistoryList(h, { changes: history.value, now: h.props.now })
            : AsyncResult.isFailure(history)
              ? ErrorState(h, {
                  status: failedStatus(history),
                  what: "the history",
                  onRetry: ExperimentPageMessage.ClickedRetry(),
                  retrying,
                })
              : LoadingBlock(h, "Loading the history"),
        ],
      }),
      confirmDialog(h, item, confirming?.action ?? null, busy),
      ToastRegion(h, { toast, onDismiss: ExperimentPageMessage.ClickedDismissToast() }),
    );
  },
});
