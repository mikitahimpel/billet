import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { ListSavedFunnels } from "../funnels/funnels-api.ts";
import { AdminRoute, pushHistory } from "../routes.ts";
import { ChartCard, ChartTable, LineChart, StatGrid, StatTile } from "../ui/chart.ts";
import { countDelta, tileDelta } from "../ui/delta.ts";
import { FilterBar, FilterSelect } from "../ui/filter-select.ts";
import { EmptyState, ErrorState, failedStatus, LoadingPage } from "../ui/states.ts";
import { Segmented } from "../ui/table.ts";
import {
  effectiveSplit,
  ENGINE_NOTES,
  formatTrend,
  groupName,
  INTERVALS,
  METRICS,
  metricLabel,
  PLAIN_SPLITS,
  pointLabels,
  RANGES,
  sourceLabel,
  splitOf,
  splitValue,
  TOTALS_SHOWN,
  trendReadout,
  trendSeries,
} from "./trend-view.ts";
import type { Trends } from "@billet/contracts-admin-api/trends";
import { GetTrends } from "./trends-api.ts";
import { pageTitle } from "../ui/page-title.ts";
import { TrendInterval, TrendMetric, TrendRange } from "@billet/contracts-admin-api/trends";

const TrendsRoute = AdminRoute.subset(["Trends"]);
type TrendsRoute = typeof TrendsRoute.Type;

const READ_HINT = "Hover, or focus the chart and use the arrow keys, to read a point.";

export const TrendsPageMessage = UiSchema.TaggedEnum({
  PickedEvent: { value: Schema.String },
  PickedMetric: { value: TrendMetric },
  PickedInterval: { value: TrendInterval },
  PickedRange: { value: TrendRange },
  PickedSplit: { value: Schema.String },
  HoveredPoint: { index: Schema.NullOr(Schema.Number) },
  ClickedRetry: {},
});

const TrendsPageDef = Html.component({
  name: "TrendsPage",
  props: Schema.Struct({ route: TrendsRoute }),
  model: Schema.Struct({ hovered: Schema.NullOr(Schema.Number) }),
  message: TrendsPageMessage,
  queries: {
    events: { query: ListSavedFunnels, args: () => ({}) },
    trends: {
      query: GetTrends,
      args: ({ props }) => {
        const { search } = props.route;
        return {
          event: search.event,
          metric: search.metric,
          interval: search.interval,
          range: search.range,
          split: effectiveSplit(search.split, search.key),
          key: search.key,
        };
      },
    },
  },
});

const patch = (route: TrendsRoute, search: Partial<TrendsRoute["search"]>) =>
  Router.patchSearch(AdminRoute, route, search, pushHistory).pipe(Command.asNoop);

const totals = TrendsPageDef.fragment((h, answer: Trends) => {
  const { metric, range } = answer.query;
  return StatGrid(h)
    .class("fitted")
    .children(
      answer.groups.slice(0, TOTALS_SHOWN).map((group) =>
        StatTile(h, {
          label: group.group === "all" ? `${metricLabel(metric)}, ${range} days` : group.group,
          value: formatTrend(group.total, metric),
          delta: tileDelta(countDelta(group.total, group.previousTotal)),
          hint: `vs previous ${range} days`,
        }).key(group.group),
      ),
    );
});

const trendCard = TrendsPageDef.fragment((h, answer: Trends, hovered: number | null) => {
  const { metric, interval, event } = answer.query;
  const series = trendSeries(answer);
  const xLabels = pointLabels(answer);
  const lone = answer.groups.length === 1;
  const points = answer.groups[0]?.points ?? [];
  const format = (value: number) => formatTrend(value, metric);
  const lines = `${answer.groups.length} line${lone ? "" : "s"}`;
  return ChartCard(h, {
    title: `${event}: ${metricLabel(metric).toLowerCase()}`,
    description: ENGINE_NOTES[answer.engine],
    legend: series.map((line) => ({ name: line.name, tone: line.tone })),
    children: [
      h.p
        .class("readout")
        .attr("aria-live", "polite")
        .children((hovered === null ? null : trendReadout(answer, hovered)) ?? READ_HINT),
      LineChart(h, {
        label: `${event}, ${metricLabel(metric).toLowerCase()}, ${lines}`,
        xLabels,
        series,
        format,
        fill: lone,
        wide: true,
        hovered,
        onHover: (index) => TrendsPageMessage.HoveredPoint({ index }),
      }),
      ChartTable(h, {
        caption: `${event} by ${interval}`,
        summary: "Every value as a table",
        xTitle: interval === "week" ? "Week of" : "Day",
        xLabels,
        columns: [
          ...answer.groups.map((group) => ({
            name: groupName(group.group, metric),
            values: group.points.map((point) => formatTrend(point.value, metric)),
          })),
          ...(lone
            ? [
                {
                  name: "Period before",
                  values: points.map((point) => formatTrend(point.previous, metric)),
                },
              ]
            : []),
          { name: "Source", values: points.map((point) => sourceLabel(point.source)) },
        ],
      }),
    ],
  });
});

export const TrendsPage = TrendsPageDef.make({
  init: () => ({ hovered: null }),
  update: {
    PickedEvent: ($, { value }) => $.run(patch($.props.route, { event: value })),
    PickedMetric: ($, { value }) => $.run(patch($.props.route, { metric: value })),
    PickedInterval: ($, { value }) =>
      $.evolve({ hovered: null }).run(patch($.props.route, { interval: value })),
    PickedRange: ($, { value }) =>
      $.evolve({ hovered: null }).run(patch($.props.route, { range: value })),
    PickedSplit: ($, { value }) => $.run(patch($.props.route, splitOf(value))),
    HoveredPoint: ($, { index }) => $.evolve({ hovered: index }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, { hovered }) => {
    const { search } = h.props.route;
    const events = h.queries.events;
    const trends = h.queries.trends;
    const retrying = h.isRunning(ReloadPanel);
    const split = effectiveSplit(search.split, search.key);
    const experiments = AsyncResult.isSuccess(trends) ? trends.value.experiments : [];

    const controls = FilterBar(h).children(
      FilterSelect(h, {
        label: "Event",
        value: search.event,
        options: (AsyncResult.isSuccess(events) ? events.value.events : [search.event]).map(
          (event) => ({ value: event, label: event }),
        ),
        onPick: (value) => TrendsPageMessage.PickedEvent({ value }),
      }),
      Segmented(h, {
        name: "metric",
        label: "Measure",
        value: search.metric,
        segments: METRICS,
        onPick: (value) => TrendsPageMessage.PickedMetric({ value }),
      }),
      Segmented(h, {
        name: "interval",
        label: "Interval",
        value: search.interval,
        segments: INTERVALS,
        onPick: (value) => TrendsPageMessage.PickedInterval({ value }),
      }),
      Segmented(h, {
        name: "range",
        label: "Range",
        value: search.range,
        segments: RANGES,
        onPick: (value) => TrendsPageMessage.PickedRange({ value }),
      }),
      FilterSelect(h, {
        label: "Split by",
        value: splitValue(split, search.key),
        options: [
          ...PLAIN_SPLITS,
          ...experiments.map((key) => ({ value: `variant:${key}`, label: `Variant of ${key}` })),
        ],
        onPick: (value) => TrendsPageMessage.PickedSplit({ value }),
      }),
    );

    const body = () => {
      if (AsyncResult.isFailure(trends)) {
        return ErrorState(h, {
          status: failedStatus(trends),
          what: "this trend",
          onRetry: TrendsPageMessage.ClickedRetry(),
          retrying,
        });
      }
      if (!AsyncResult.isSuccess(trends))
        return LoadingPage(h, "Loading the trend", ["stats", "chart"]);
      if (trends.value.groups.length === 0) {
        return EmptyState(h, {
          icon: "chart",
          boxed: true,
          title: "Nothing yet",
          body: `No ${search.event} in this range or the one before.`,
        });
      }
      return h.div
        .class("stack")
        .children(totals(h, trends.value), trendCard(h, trends.value, hovered));
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Trends"),
            h.p.children(
              "Any event over time. Points resting on fewer than 5 pairs (or people, before " +
                "pairing) show as gaps.",
            ),
          ),
        ),
      controls,
      body(),
    );
  },
});
