import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, DayRange, pushHistory } from "../routes.ts";
import {
  BarList,
  ChartCard,
  ChartTable,
  IntervalBar,
  LineChart,
  readoutOf,
  type Series,
  Sparkline,
  StatGrid,
  StatTile,
} from "../ui/chart.ts";
import { countDelta, shareDelta, tileDelta } from "../ui/delta.ts";
import { dayLabel, formatInterval, formatNumber, formatPercent } from "../ui/format.ts";
import { EmptyState, ErrorState, failedStatus, LoadingPage } from "../ui/states.ts";
import { DayRangePicker } from "../ui/range-picker.ts";
import type { Overview, ShareStat, Stat } from "@billet/contracts-admin-api/analytics";
import { GetOverview } from "./overview-api.ts";
import { funnelRows, funnelStarted } from "./overview-funnel.ts";
import { pageTitle } from "../ui/page-title.ts";

const OverviewRoute = AdminRoute.subset(["Overview"]);

export const OverviewPageMessage = UiSchema.TaggedEnum({
  PickedDays: { days: DayRange },
  HoveredActive: { index: Schema.NullOr(Schema.Number) },
  HoveredNotes: { index: Schema.NullOr(Schema.Number) },
  ClickedRetry: {},
});

const OverviewPageDef = Html.component({
  name: "OverviewPage",
  props: Schema.Struct({ route: OverviewRoute }),
  model: Schema.Struct({
    hoveredActive: Schema.NullOr(Schema.Number),
    hoveredNotes: Schema.NullOr(Schema.Number),
  }),
  message: OverviewPageMessage,
  queries: {
    overview: { query: GetOverview, args: ({ props }) => ({ days: props.route.search.days }) },
  },
});

const countTile = OverviewPageDef.fragment(
  (h, label: string, stat: Stat, format: (value: number) => string, days: number) =>
    StatTile(h, {
      label,
      value: stat.current === null ? "—" : format(stat.current),
      delta: tileDelta(countDelta(stat.current, stat.previous)),
      hint: `vs previous ${days} days`,
      chart: Sparkline(h, { values: stat.series, label: `${label}, each day of the range` }),
    }),
);

const shareTile = OverviewPageDef.fragment((h, label: string, stat: ShareStat, noun: string) => {
  const { current } = stat;
  const interval = current.interval;
  return StatTile(h, {
    label,
    value: formatPercent(current.share ?? null),
    delta: tileDelta(shareDelta(current.share, stat.previous.share)),
    hint:
      current.of > 0
        ? `${formatNumber(current.count)} of ${formatNumber(current.of)} ${noun}`
        : `No ${noun} in this range yet`,
    chart:
      current.share !== undefined && interval !== undefined
        ? IntervalBar(h, {
            low: interval.low,
            high: interval.high,
            point: current.share,
            label: `${formatPercent(current.share)}, 95% interval ${formatInterval(interval)}`,
          })
        : undefined,
  });
});

const hasEvents = (overview: Overview) =>
  overview.totals.users > 0 || overview.daily.some((day) => day.dau > 0 || day.notes > 0);

interface Hovered {
  readonly active: number | null;
  readonly notes: number | null;
}

const activity = OverviewPageDef.fragment((h, overview: Overview, hovered: Hovered) => {
  const xLabels = overview.daily.map((day) => dayLabel(day.day));
  const active: ReadonlyArray<Series> = [
    { name: "Daily", tone: "s1", values: overview.daily.map((day) => day.dau) },
    { name: "Weekly", tone: "s3", values: overview.daily.map((day) => day.wau) },
  ];
  const notes: ReadonlyArray<Series> = [
    { name: "Notes", tone: "s1", values: overview.daily.map((day) => day.notes) },
  ];
  const format = (value: number) => formatNumber(value);
  const activeChart = { xLabels, series: active, format };
  const notesChart = { xLabels, series: notes, format };
  const tableOf = (title: string, series: ReadonlyArray<Series>) =>
    ChartTable(h, {
      caption: title,
      xTitle: "Day",
      xLabels,
      columns: series.map((one) => ({
        name: one.name,
        values: one.values.map((value) => formatNumber(value)),
      })),
    });
  return h.div.class("chart-row").children(
    ChartCard(h, {
      title: "Active people",
      description:
        readoutOf(activeChart, hovered.active) ??
        "Opened the app or a room, or sent a note, per UTC day; weekly is the 7 days ending that day.",
      legend: active.map(({ name, tone }) => ({ name, tone })),
      children: [
        LineChart(h, {
          label: "Active people per day, daily and weekly",
          ...activeChart,
          fill: true,
          hovered: hovered.active,
          onHover: (index) => OverviewPageMessage.HoveredActive({ index }),
        }),
        tableOf("Active people per day", active),
      ],
    }),
    ChartCard(h, {
      title: "Notes sent",
      description: readoutOf(notesChart, hovered.notes) ?? "Notes sent per UTC day.",
      children: [
        LineChart(h, {
          label: "Notes sent per day",
          ...notesChart,
          fill: true,
          hovered: hovered.notes,
          onHover: (index) => OverviewPageMessage.HoveredNotes({ index }),
        }),
        tableOf("Notes sent per day", notes),
      ],
    }),
  );
});

const figures = OverviewPageDef.fragment((h, overview: Overview, hovered: Hovered) => {
  const { stats } = overview;
  const days = overview.range.days;
  return h.div.class("stack").children(
    StatGrid(h).children(
      countTile(h, "Installs", stats.installs, (value) => formatNumber(value, 0), days),
      countTile(h, "Daily active", stats.dau, (value) => formatNumber(value, 1), days),
      countTile(h, "Weekly active", stats.wau, (value) => formatNumber(value, 0), days),
      countTile(h, "New pairs", stats.newPairs, (value) => formatNumber(value, 0), days),
      shareTile(h, "Pair completion", stats.pairCompletion, "inviters"),
      countTile(
        h,
        "Notes per pair / day",
        stats.notesPerPairPerDay,
        (value) => value.toFixed(2),
        days,
      ),
      shareTile(h, "D1 retention", stats.d1, "pairs"),
      shareTile(h, "D7 retention", stats.d7, "pairs"),
    ),
    h.p
      .class("page-note")
      .children(
        "Pair completion and retention count the inviters and pairs that started in the range. " +
          "With a few dozen pairs one couple moves a rate by several points: a tile's bar is its " +
          "95% interval.",
      ),
    activity(h, overview, hovered),
  );
});

const funnel = OverviewPageDef.fragment((h, overview: Overview) =>
  ChartCard(h, {
    title: "Funnel",
    description: "All time · each step's conversion from the one before.",
    children: [
      funnelStarted(overview.funnel)
        ? BarList(h, { label: "Funnel", rows: funnelRows(overview.funnel) })
        : EmptyState(h, { icon: "chart", title: "No funnel yet", body: "No one has signed in." }),
    ],
  }),
);

export const OverviewPage = OverviewPageDef.make({
  init: () => ({ hoveredActive: null, hoveredNotes: null }),
  update: {
    PickedDays: ($, { days }) =>
      $.evolve({ hoveredActive: null, hoveredNotes: null }).run(
        Router.patchSearch(AdminRoute, $.props.route, { days }, pushHistory).pipe(Command.asNoop),
      ),
    HoveredActive: ($, { index }) => $.evolve({ hoveredActive: index }),
    HoveredNotes: ($, { index }) => $.evolve({ hoveredNotes: index }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, model) => {
    const overview = h.queries.overview;
    const hovered = { active: model.hoveredActive, notes: model.hoveredNotes };
    const days = h.props.route.search.days;
    const range = AsyncResult.isSuccess(overview)
      ? `${dayLabel(overview.value.range.from)} – ${dayLabel(overview.value.range.to)} · `
      : "";

    const body = () => {
      if (AsyncResult.isFailure(overview)) {
        return ErrorState(h, {
          status: failedStatus(overview),
          what: "the overview",
          onRetry: OverviewPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(overview))
        return LoadingPage(h, "Loading the overview", ["stats", "chart", "chart"]);
      return h.div
        .class("stack")
        .attr("aria-busy", overview.waiting ? "true" : "false")
        .children(
          hasEvents(overview.value)
            ? figures(h, overview.value, hovered)
            : EmptyState(h, {
                icon: "inbox",
                boxed: true,
                title: "No data yet",
                body:
                  "Nothing is counted in D1 (pair_events) yet. Numbers appear once someone " +
                  "signs in and opens the app on this stage.",
              }),
          funnel(h, overview.value),
        );
    };

    return h.div.children(
      h.header.class("page-head").children(
        h.div.children(
          pageTitle(h).children("Overview"),
          h.p.children(`${range}UTC days · compared with the ${days} days before`),
        ),
        h.div.class("actions").children(
          DayRangePicker(h, {
            value: days,
            onPick: (value) => OverviewPageMessage.PickedDays({ days: value }),
          }),
        ),
      ),
      body(),
    );
  },
});
