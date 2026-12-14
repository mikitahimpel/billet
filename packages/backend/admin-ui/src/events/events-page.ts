import { Command, Router, UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html, HtmlCommand, HtmlSubscription } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import type { AdminApiError } from "../ui/admin-http.ts";
import { AdminRoute, DayRange, pushHistory } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { Sparkline } from "../ui/chart.ts";
import { Banner } from "../ui/field.ts";
import { countDelta } from "../ui/delta.ts";
import { dayLabel, formatNumber, formatPercent } from "../ui/format.ts";
import { PageSection } from "../ui/section.ts";
import { Icon } from "../ui/icons.ts";
import { DayRangePicker } from "../ui/range-picker.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus } from "../ui/states.ts";
import { Segmented, SkeletonRows, SortHeader, TableFrame } from "../ui/table.ts";
import { EventColumn, nextSort, SourceFilter, visibleEvents } from "./event-list.ts";
import type {
  AppEvent,
  AppEvents,
  HintArm,
  HintRate,
  TopDetails,
} from "@billet/contracts-admin-api/panel";
import { GetAppEvents } from "./events-api.ts";
import { pageTitle } from "../ui/page-title.ts";

const EventsRoute = AdminRoute.subset(["Events"]);

export const EventsPageMessage = UiSchema.TaggedEnum({
  PickedDays: { days: DayRange },
  UpdatedQuery: { value: Schema.String },
  PickedSource: { value: SourceFilter },
  ClickedColumn: { column: EventColumn },
  PressedSlash: {},
  CompletedFocusSearch: {},
  ClickedClearFilters: {},
  ClickedRetry: {},
});

const SearchRef = Html.ref("EventSearch", "input");

const COLUMNS: ReadonlyArray<{
  readonly column: EventColumn | null;
  readonly label: (days: string) => string;
  readonly numeric?: true;
  readonly optional?: true;
}> = [
  { column: "name", label: () => "Event" },
  { column: "source", label: () => "Source", optional: true },
  { column: "total", label: (days) => `Last ${days} days`, numeric: true },
  { column: "change", label: () => "Change", numeric: true },
  { column: null, label: () => "Trend", optional: true },
  { column: "pairs7d", label: () => "Pairs, 7 days", numeric: true, optional: true },
  { column: "people", label: () => "People", numeric: true, optional: true },
  { column: "lastDay", label: () => "Last landed" },
  { column: "firstDay", label: () => "First landed", optional: true },
];

const SOURCES: ReadonlyArray<readonly [SourceFilter, string]> = [
  ["all", "All"],
  ["app", "From the app"],
  ["server", "From the server"],
];

/** What each name in "Most chosen" counts, in words. */
const TOP_TITLES: Readonly<Record<string, string>> = {
  CatChosen: "Cats chosen",
  ShopItemBought: "Items bought",
  ShopItemViewed: "Items looked at in the shop",
  ShopBundleBought: "Bundles bought",
  ShopOfferViewed: "Offers seen in the shop",
  ShopGiftSent: "Gifts bought for the partner",
  RoomItemPlaced: "Pieces put in the room",
  CatPlayed: "Toys played with",
  TrickDone: "Tricks done",
  TemperamentShown: "Temperaments shown",
  WidgetAdded: "Widgets added, by family",
  WidgetRemoved: "Widgets removed, by family",
  AppFirstLaunched: "Installs, by where they came from",
  AppFirstLaunchedStorefront: "Installs, by App Store country",
  InviteShared: "Invites shared, by channel",
  InviteLinkOpened: "Invite links opened: in the app, after installing, or on the web",
  PushReceived: "Notifications received, by kind",
  PushOpened: "Notifications opened, by kind",
  PaywallShown: "Plus offer seen, by where",
  PurchaseCompleted: "Plus bought, by plan",
  PurchaseFailed: "Plus purchases that failed, by why",
  NoteReacted: "Reactions to notes",
  PairDissolved: "Pairs ended, by why",
  PartnerLeft: "Partners left behind, by why",
};

const EventsModel = Schema.Struct({
  query: Schema.String,
  source: SourceFilter,
  column: EventColumn,
  direction: SortDirection,
});
type EventsModel = typeof EventsModel.Type;

const EventsPageDef = Html.component({
  name: "EventsPage",
  props: Schema.Struct({ route: EventsRoute }),
  model: EventsModel,
  message: EventsPageMessage,
  queries: {
    events: { query: GetAppEvents, args: ({ props }) => ({ days: props.route.search.days }) },
  },
});

const eventHref = (name: string, days: DayRange) =>
  AdminRoute.print(AdminRoute.Event({ params: { name }, search: { days } }));

const deltaCell = EventsPageDef.fragment((h, event: AppEvent) => {
  const delta = countDelta(event.total, event.previousTotal);
  return delta.direction === "none"
    ? h.span.class("faint").children("—")
    : h.span.class("delta", delta.direction).children(delta.text);
});

const eventRow = EventsPageDef.fragment((h, event: AppEvent) =>
  h.tr
    .key(event.name)
    .class("linked")
    .children(
      h.td.children(
        h.a
          .class("row-link", "mono")
          .attr("href", eventHref(event.name, h.props.route.search.days))
          .children(event.name),
        h.div.class("muted").children(event.label),
      ),
      h.td
        .class("optional")
        .children(Badge(h, { tone: "neutral", text: event.source === "app" ? "app" : "server" })),
      h.td.class("num").children(formatNumber(event.total)),
      h.td.class("num").children(deltaCell(h, event)),
      h.td
        .class("optional", "trend-cell")
        .children(Sparkline(h, { values: event.daily, label: `${event.name} per day` })),
      h.td.class("num", "optional").children(formatNumber(event.pairs7d)),
      h.td.class("num", "optional").children(formatNumber(event.people)),
      h.td.children(
        event.lastDay === null
          ? Badge(h, { tone: "warn", text: "not seen yet" })
          : dayLabel(event.lastDay),
      ),
      h.td
        .class("optional", "muted")
        .children(event.firstDay === null ? "—" : dayLabel(event.firstDay)),
    ),
);

const eventTable = EventsPageDef.fragment(
  (h, answer: AsyncResult.AsyncResult<AppEvents, AdminApiError>, model: EventsModel) => {
    const days = h.props.route.search.days;
    const events = AsyncResult.isSuccess(answer) ? answer.value.events : [];
    const rows = visibleEvents(events, model);
    const countOf = (source: SourceFilter) =>
      source === "all" ? events.length : events.filter((event) => event.source === source).length;

    const head = h.thead.children(
      h.tr.children(
        COLUMNS.map(({ column, label, numeric, optional }) =>
          column === null
            ? h.th
                .key("trend")
                .attr("scope", "col")
                .class(optional === true && "optional")
                .children(label(days))
            : SortHeader(h, {
                label: label(days),
                sorted: model.column === column ? model.direction : null,
                numeric: numeric === true,
                optional: optional === true,
                onClick: EventsPageMessage.ClickedColumn({ column }),
              }).key(column),
        ),
      ),
    );

    const toolbar = h.div.class("toolbar").children(
      h.div.class("search").children(
        Icon(h, "search"),
        Input(h, {
          props: { value: model.query },
          onUpdate: ({ value }) => EventsPageMessage.UpdatedQuery({ value }),
        })
          .ref(SearchRef)
          .class("input")
          .attr("type", "search")
          .attr("aria-label", "Search events")
          .attr("aria-keyshortcuts", "/")
          .attr("placeholder", "Search events"),
        model.query === "" && h.kbd.attr("aria-hidden", "true").children("/"),
      ),
      Segmented(h, {
        name: "source",
        label: "Source",
        value: model.source,
        segments: SOURCES.map(([value, label]) => ({
          value,
          label,
          count: AsyncResult.isSuccess(answer) ? countOf(value) : undefined,
        })),
        onPick: (value) => EventsPageMessage.PickedSource({ value }),
      }),
      AsyncResult.isSuccess(answer) &&
        h.span
          .class("count")
          .attr("aria-live", "polite")
          .children(
            rows.length === events.length
              ? `${events.length} events`
              : `${rows.length} of ${events.length}`,
          ),
    );

    if (!AsyncResult.isSuccess(answer)) {
      return h.div.children(
        toolbar,
        TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading events"),
              head,
              SkeletonRows(h, COLUMNS.length),
            ),
        ),
      );
    }
    return h.div.children(
      toolbar,
      TableFrame(h).children(
        h.table
          .class("data")
          .children(
            h.caption.class("visually-hidden").children("Events from the app and the server"),
            head,
            h.tbody.children(rows.map((event) => eventRow(h, event))),
          ),
        events.length === 0
          ? EmptyState(h, { icon: "inbox", title: "No events", body: "The contract lists none." })
          : rows.length === 0 &&
              EmptyState(h, {
                icon: "search",
                title: "Nothing matches",
                body: "Try another word, or clear the search.",
                actions: [
                  h.button
                    .attr("type", "button")
                    .class("button", "small")
                    .on("click", EventsPageMessage.ClickedClearFilters())
                    .children("Clear filters"),
                ],
              }),
      ),
    );
  },
);

const topCard = EventsPageDef.fragment((h, top: TopDetails) =>
  h.section
    .key(top.name)
    .class("card")
    .attr("aria-label", TOP_TITLES[top.name] ?? top.name)
    .children(
      h.header
        .class("card-head")
        .children(
          h.div.children(
            h.h2.children(TOP_TITLES[top.name] ?? top.name),
            h.p.class("mono").children(top.name),
          ),
        ),
      h.ol
        .class("top-list")
        .children(
          top.items.map((item) =>
            h.li
              .key(item.detail)
              .children(
                h.span.class("mono").children(item.detail),
                h.span
                  .class("top-count")
                  .children(
                    h.b.children(formatNumber(item.count)),
                    item.total !== undefined &&
                      h.span.class("muted").children(` · ${formatNumber(item.total)} coins`),
                  ),
              ),
          ),
        ),
    ),
);

const mostChosen = EventsPageDef.fragment((h, answer: AppEvents, range: string) => {
  const shown = answer.top.filter((top) => top.items.length > 0);
  return PageSection(h, {
    title: "Most chosen",
    description: `${range} · times chosen; items bought also show coins spent`,
    children: [
      shown.length > 0
        ? h.div.class("top-grid").children(shown.map((top) => topCard(h, top)))
        : EmptyState(h, {
            icon: "inbox",
            boxed: true,
            title: "Nothing chosen in this range",
            body: "Cats, shop items, room pieces, toys and tricks appear here once apps report them.",
          }),
    ],
  });
});

const armText = (arm: HintArm) =>
  `${arm.actedRate === null ? "too few" : formatPercent(arm.actedRate)} · ${formatNumber(arm.acted)} of ${formatNumber(arm.shown)}`;

const liftText = (lift: number | null) =>
  lift === null ? "—" : `${lift >= 0 ? "+" : ""}${(lift * 100).toFixed(1)} pts`;

const hintRates = EventsPageDef.fragment((h, hints: ReadonlyArray<HintRate>, range: string) =>
  PageSection(h, {
    title: "Hints against the holdout",
    description:
      `${range} · shown to acted (the action within 24 hours of the show); the holdout sees ` +
      "no hints and reports the ones it would have had",
    children: [
      hints.length === 0
        ? EmptyState(h, {
            icon: "inbox",
            boxed: true,
            title: "No hints reported yet",
            body: "Rows appear once apps report TipShown.",
          })
        : TableFrame(h).children(
            h.table
              .class("data")
              .children(
                h.caption.class("visually-hidden").children("Hints against the holdout"),
                h.thead.children(
                  h.tr.children(
                    h.th.attr("scope", "col").children("Hint"),
                    h.th.attr("scope", "col").children("Saw it"),
                    h.th.attr("scope", "col").children("Holdout"),
                    h.th.attr("scope", "col").class("num").children("Lift"),
                    h.th.attr("scope", "col").class("num").children("Closed with X"),
                  ),
                ),
                h.tbody.children(
                  hints.map((hint) =>
                    h.tr
                      .key(hint.hint)
                      .children(
                        h.td.class("mono").children(hint.hint),
                        h.td.children(armText(hint.show)),
                        h.td.children(armText(hint.hold)),
                        h.td.class("num").children(liftText(hint.lift)),
                        h.td.class("num").children(formatNumber(hint.show.dismissed)),
                      ),
                  ),
                ),
              ),
          ),
    ],
  }),
);

export const EventsPage = EventsPageDef.make({
  init: () => ({ query: "", source: "all", column: "total", direction: "descending" }),
  update: {
    PickedDays: ($, { days }) =>
      $.run(
        Router.patchSearch(AdminRoute, $.props.route, { days }, pushHistory).pipe(Command.asNoop),
      ),
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    PickedSource: ($, { value }) => $.evolve({ source: value }),
    ClickedColumn: ($, { column }) => $.evolve(nextSort($.model, column)),
    PressedSlash: ($) =>
      $.run(HtmlCommand.focus(SearchRef, () => EventsPageMessage.CompletedFocusSearch())),
    CompletedFocusSearch: ($) => $.model,
    ClickedClearFilters: ($) => $.evolve({ query: "", source: "all" }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  subscriptions: () => [
    HtmlSubscription.shortcuts([{ key: "/", message: EventsPageMessage.PressedSlash() }]),
  ],
  view: (h, model) => {
    const answer = h.queries.events;
    const days = h.props.route.search.days;
    const range = AsyncResult.isSuccess(answer)
      ? `${dayLabel(answer.value.range.from)} – ${dayLabel(answer.value.range.to)}`
      : `The last ${days} days`;

    const body = () => {
      if (AsyncResult.isFailure(answer)) {
        return ErrorState(h, {
          status: failedStatus(answer),
          what: "the events",
          onRetry: EventsPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      const value = AsyncResult.isSuccess(answer) ? answer.value : null;
      const seen = value?.events.some((event) => event.lastDay !== null) ?? true;
      return h.div.class("stack").children(
        !seen &&
          Banner(h, {
            tone: "warn",
            children: [
              h.p.children(
                h.b.children("No events recorded yet. "),
                "Basin has no events for this stage. The app reports after sign-in; the " +
                  "server counts invites, pairs and notes as they happen.",
              ),
            ],
          }),
        eventTable(h, answer, model),
        h.p
          .class("page-note")
          .children(
            "Counts come from Basin (analytics.events) by UTC day. An event the app does not send yet " +
              "shows “not seen yet” until its first report lands.",
          ),
        value !== null && mostChosen(h, value, range),
        value !== null && hintRates(h, value.hints, range),
      );
    };

    return h.div.children(
      h.header.class("page-head").children(
        h.div.children(
          pageTitle(h).children("In the app"),
          h.p.children(`${range} · what the app and the server count, and when each event landed`),
        ),
        h.div.class("actions").children(
          DayRangePicker(h, {
            value: days,
            onPick: (value) => EventsPageMessage.PickedDays({ days: value }),
          }),
        ),
      ),
      body(),
    );
  },
});
