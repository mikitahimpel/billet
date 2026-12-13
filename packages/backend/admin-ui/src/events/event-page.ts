import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, DayRange, pushHistory } from "../routes.ts";
import {
  ChartCard,
  ChartTable,
  LineChart,
  readoutOf,
  type Series,
  StatGrid,
  StatTile,
} from "../ui/chart.ts";
import { countDelta, tileDelta } from "../ui/delta.ts";
import { dayLabel, formatNumber } from "../ui/format.ts";
import { DayRangePicker } from "../ui/range-picker.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import type { AppEvent } from "@billet/contracts-admin-api/panel";
import { GetAppEvents } from "./events-api.ts";
import { pageTitle } from "../ui/page-title.ts";

const EventRoute = AdminRoute.subset(["Event"]);

export const EventPageMessage = UiSchema.TaggedEnum({
  PickedDays: { days: DayRange },
  Hovered: { index: Schema.NullOr(Schema.Number) },
  ClickedRetry: {},
});

const EventPageDef = Html.component({
  name: "EventPage",
  props: Schema.Struct({ route: EventRoute }),
  model: Schema.Struct({ hovered: Schema.NullOr(Schema.Number) }),
  message: EventPageMessage,
  queries: {
    events: { query: GetAppEvents, args: ({ props }) => ({ days: props.route.search.days }) },
  },
});

const figures = EventPageDef.fragment(
  (h, event: AppEvent, days: ReadonlyArray<string>, hovered: number | null) => {
    const span = h.props.route.search.days;
    const xLabels = days.map(dayLabel);
    const series: ReadonlyArray<Series> = [{ name: event.name, tone: "s1", values: event.daily }];
    const chart = { xLabels, series, format: (value: number) => formatNumber(value) };
    return h.div.class("stack").children(
      StatGrid(h).children(
        StatTile(h, {
          label: `Total, ${span} days`,
          value: formatNumber(event.total),
          delta: tileDelta(countDelta(event.total, event.previousTotal)),
          hint: `vs previous ${span} days`,
        }),
        StatTile(h, {
          label: "Pairs, last 7 days",
          value: formatNumber(event.pairs7d),
          hint: "did it at least once",
        }),
        StatTile(h, { label: "People in range", value: formatNumber(event.people) }),
        StatTile(h, {
          label: "Landed",
          value: event.lastDay === null ? "—" : dayLabel(event.lastDay),
          hint: event.firstDay === null ? "never recorded" : `first on ${dayLabel(event.firstDay)}`,
        }),
      ),
      ChartCard(h, {
        title: "Per day",
        description: readoutOf(chart, hovered) ?? "Each UTC day of the range.",
        children:
          event.total > 0
            ? [
                LineChart(h, {
                  label: `${event.name} per day`,
                  ...chart,
                  fill: true,
                  wide: true,
                  hovered: hovered,
                  onHover: (index) => EventPageMessage.Hovered({ index }),
                }),
                ChartTable(h, {
                  caption: `${event.name} per day`,
                  xTitle: "Day",
                  xLabels,
                  columns: [{ name: event.name, values: event.daily.map((n) => formatNumber(n)) }],
                }),
              ]
            : [
                EmptyState(h, {
                  icon: "chart",
                  title: "None in this range",
                  body:
                    event.lastDay === null
                      ? "It has never been recorded."
                      : `Last seen ${dayLabel(event.lastDay)}.`,
                }),
              ],
      }),
    );
  },
);

export const EventPage = EventPageDef.make({
  init: () => ({ hovered: null }),
  update: {
    PickedDays: ($, { days }) =>
      $.evolve({ hovered: null }).run(
        Router.patchSearch(AdminRoute, $.props.route, { days }, pushHistory).pipe(Command.asNoop),
      ),
    Hovered: ($, { index }) => $.evolve({ hovered: index }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, model) => {
    const answer = h.queries.events;
    const { name } = h.props.route.params;
    const event = AsyncResult.isSuccess(answer)
      ? answer.value.events.find((candidate) => candidate.name === name)
      : undefined;
    const lede = () => {
      if (!AsyncResult.isSuccess(answer) || event === undefined) return "";
      const source = event.source === "app" ? "Sent by the app" : "Counted by the server";
      const { from, to } = answer.value.range;
      return `${event.label} · ${source} · ${dayLabel(from)} – ${dayLabel(to)}`;
    };

    const body = () => {
      if (AsyncResult.isFailure(answer)) {
        return ErrorState(h, {
          status: failedStatus(answer),
          what: "the event",
          onRetry: EventPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(answer)) return LoadingBlock(h, `Loading ${name}`);
      if (event === undefined) {
        return EmptyState(h, {
          icon: "search",
          boxed: true,
          title: "No such event",
          body: "It isn't in the event contract.",
        });
      }
      return figures(h, event, answer.value.days, model.hovered);
    };

    return h.div.children(
      h.header.class("page-head").children(
        h.div.children(
          pageTitle(h).children(h.span.class("mono").children(name)),
          h.p.children(lede()),
        ),
        h.div.class("actions").children(
          DayRangePicker(h, {
            value: h.props.route.search.days,
            onPick: (value) => EventPageMessage.PickedDays({ days: value }),
          }),
        ),
      ),
      body(),
    );
  },
});
