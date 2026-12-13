import { UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html, HtmlCommand, HtmlSubscription } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { stateOf } from "../flags/flag-list.ts";
import { ReloadPanel } from "../flags/flags-api.ts";
import { toneOf } from "../flags/flags-page.ts";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { formatNumber } from "../ui/format.ts";
import { Icon } from "../ui/icons.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus } from "../ui/states.ts";
import { Segmented, SkeletonRows, SortHeader, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import {
  ExperimentColumn,
  experimentsOf,
  pairsIn,
  StatusFilter,
  statusMatches,
  verdictSummary,
  visibleExperiments,
} from "./experiment-list.ts";
import type { ExperimentItem } from "@billet/contracts-admin-api/experiments";
import { ListExperiments } from "./experiments-api.ts";
import { pageTitle } from "../ui/page-title.ts";

export const ExperimentsPageMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  PickedStatus: { value: StatusFilter },
  ClickedColumn: { column: ExperimentColumn },
  PressedSlash: {},
  CompletedFocusSearch: {},
  ClickedClearFilters: {},
  ClickedRetry: {},
});

const SearchRef = Html.ref("ExperimentSearch", "input");

const COLUMNS: ReadonlyArray<{
  readonly column: ExperimentColumn;
  readonly label: string;
  readonly numeric?: true;
  readonly optional?: true;
}> = [
  { column: "key", label: "Experiment" },
  { column: "state", label: "Status" },
  { column: "exposure", label: "Exposure", numeric: true, optional: true },
  { column: "variants", label: "Variants", numeric: true, optional: true },
  { column: "pairs", label: "Pairs", numeric: true },
  { column: "result", label: "Result" },
  { column: "changed", label: "Changed", optional: true },
];

const STATUSES: ReadonlyArray<readonly [StatusFilter, string]> = [
  ["all", "All"],
  ["running", "Running"],
  ["stopped", "Stopped"],
  ["draft", "Draft"],
  ["killed", "Killed"],
];

/** Numbers read largest first on a first click; words read A to Z. */
const NUMERIC_COLUMNS: ReadonlySet<ExperimentColumn> = new Set([
  "exposure",
  "variants",
  "pairs",
  "changed",
]);

const ExperimentsPageDef = Html.component({
  name: "ExperimentsPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({
    query: Schema.String,
    status: StatusFilter,
    column: ExperimentColumn,
    direction: SortDirection,
  }),
  message: ExperimentsPageMessage,
  queries: { experiments: { query: ListExperiments, args: () => ({}) } },
});

const resultCell = ExperimentsPageDef.fragment((h, item: ExperimentItem) => {
  const summary = verdictSummary(item.results);
  const worse = (item.results?.warnings.length ?? 0) > 0;
  const verdict = (() => {
    switch (summary._tag) {
      case "NoPairs":
        return h.span.class("faint").children("No pairs yet");
      case "Ahead":
        return Badge(h, { tone: "good", text: `${summary.leader} ahead`, dot: true });
      case "NoDifference":
        return Badge(h, { tone: "neutral", text: "no difference yet" });
      case "NotEnough":
        return Badge(h, { tone: "neutral", text: "not enough data" }).class("outline");
    }
  })();
  return h.span
    .class("badges")
    .children(verdict, worse && Badge(h, { tone: "bad", text: "guardrail worse", dot: true }));
});

const experimentRow = ExperimentsPageDef.fragment((h, item: ExperimentItem) => {
  const state = stateOf(item.config);
  return h.tr
    .key(item.key)
    .class("linked")
    .children(
      h.td.children(
        h.a
          .class("row-link", "mono")
          .attr("href", AdminRoute.print(AdminRoute.Experiment({ params: { key: item.key } })))
          .children(item.key),
        item.config.description !== "" &&
          h.span
            .class("cell-sub")
            .attr("title", item.config.description)
            .children(item.config.description),
      ),
      h.td.children(
        Badge(h, { tone: toneOf(state.tone), text: state.text, dot: state.tone !== "muted" }),
      ),
      h.td.class("num", "optional").children(`${formatNumber(item.config.exposure)}%`),
      h.td.class("num", "optional").children(String(item.variants.length)),
      h.td.class("num").children(formatNumber(pairsIn(item))),
      h.td.children(resultCell(h, item)),
      h.td
        .class("optional")
        .children(
          item.updatedAt === null
            ? h.span.class("faint").children("never")
            : h.span
                .attr("title", exactTime(item.updatedAt))
                .children(relativeTime(item.updatedAt, h.props.now)),
        ),
    );
});

export const ExperimentsPage = ExperimentsPageDef.make({
  init: () => ({ query: "", status: "all", column: "key", direction: "ascending" }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    PickedStatus: ($, { value }) => $.evolve({ status: value }),
    ClickedColumn: ($, { column }) => {
      const first: SortDirection = NUMERIC_COLUMNS.has(column) ? "descending" : "ascending";
      const flipped: SortDirection = $.model.direction === "ascending" ? "descending" : "ascending";
      return $.evolve({ column, direction: $.model.column === column ? flipped : first });
    },
    PressedSlash: ($) =>
      $.run(HtmlCommand.focus(SearchRef, () => ExperimentsPageMessage.CompletedFocusSearch())),
    CompletedFocusSearch: ($) => $.model,
    ClickedClearFilters: ($) => $.evolve({ query: "", status: "all" }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  subscriptions: () => [
    HtmlSubscription.shortcuts([{ key: "/", message: ExperimentsPageMessage.PressedSlash() }]),
  ],
  view: (h, model) => {
    const result = h.queries.experiments;
    const items = AsyncResult.isSuccess(result) ? experimentsOf(result.value) : [];
    const rows = visibleExperiments(items, model);

    const head = h.thead.children(
      h.tr.children(
        COLUMNS.map(({ column, label, numeric, optional }) =>
          SortHeader(h, {
            label,
            sorted: model.column === column ? model.direction : null,
            numeric: numeric === true,
            optional: optional === true,
            onClick: ExperimentsPageMessage.ClickedColumn({ column }),
          }).key(column),
        ),
      ),
    );

    const toolbar = h.div.class("toolbar").children(
      h.div.class("search").children(
        Icon(h, "search"),
        Input(h, {
          props: { value: model.query },
          onUpdate: ({ value }) => ExperimentsPageMessage.UpdatedQuery({ value }),
        })
          .ref(SearchRef)
          .class("input")
          .attr("type", "search")
          .attr("aria-label", "Search experiments")
          .attr("aria-keyshortcuts", "/")
          .attr("placeholder", "Search key, description or status"),
        model.query === "" && h.kbd.attr("aria-hidden", "true").children("/"),
      ),
      Segmented(h, {
        name: "status",
        label: "Status",
        value: model.status,
        segments: STATUSES.map(([value, label]) => ({
          value,
          label,
          count: AsyncResult.isSuccess(result)
            ? items.filter((item) => statusMatches(item, value)).length
            : undefined,
        })),
        onPick: (value) => ExperimentsPageMessage.PickedStatus({ value }),
      }),
      AsyncResult.isSuccess(result) &&
        h.span
          .class("count")
          .attr("aria-live", "polite")
          .children(
            rows.length === items.length
              ? `${items.length} experiments`
              : `${rows.length} of ${items.length}`,
          ),
    );

    const body = () => {
      if (AsyncResult.isFailure(result)) {
        return ErrorState(h, {
          status: failedStatus(result),
          what: "the experiments",
          onRetry: ExperimentsPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(result)) {
        return TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading experiments"),
              head,
              SkeletonRows(h, COLUMNS.length),
            ),
        );
      }
      if (items.length === 0) {
        return EmptyState(h, {
          icon: "flag",
          boxed: true,
          title: "No experiments yet",
          body: "Experiments defined in code (flags registry) show up here once deployed.",
        });
      }
      return TableFrame(h).children(
        h.table
          .class("data")
          .children(
            h.caption.class("visually-hidden").children("Experiments"),
            head,
            h.tbody.children(rows.map((item) => experimentRow(h, item))),
          ),
        rows.length === 0 &&
          EmptyState(h, {
            icon: "search",
            title: "No matches",
            body:
              model.query === ""
                ? "No experiment has this status."
                : `Nothing matches “${model.query.trim()}”.`,
            actions: [
              h.button
                .attr("type", "button")
                .class("button", "small")
                .on("click", ExperimentsPageMessage.ClickedClearFilters())
                .children("Clear filters"),
            ],
          }),
      );
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Experiments"),
            h.p.children(
              "Assignment is per pair. The north star: both partners sent a note on day 7.",
            ),
          ),
        ),
      !AsyncResult.isFailure(result) && toolbar,
      body(),
    );
  },
});
