import { Command, Head, Router, Subscription, UiSchema } from "@effect/ui";
import { Html, HtmlCommand } from "@effect/ui/html";
import { Clock, Effect, Schema, Stream } from "effect";
import { AsyncResult } from "effect/reactivity";
import { EventPage } from "../events/event-page.ts";
import { EventsPage } from "../events/events-page.ts";
import { FeaturesPage } from "../features/features-page.ts";
import { AuditPage } from "../audit/audit-page.ts";
import { ExperimentPage } from "../experiments/experiment-page.ts";
import { ExperimentsPage } from "../experiments/experiments-page.ts";
import { FlagPage } from "../flags/flag-page.ts";
import { JourneyPage } from "../journeys/journey-page.ts";
import { JourneysPage } from "../journeys/journeys-page.ts";
import { MaintenancePage } from "../maintenance/maintenance-page.ts";
import { PairsPage } from "../pairs/pairs-page.ts";
import { ShopItemPage } from "../shop/shop-item-page.ts";
import { ShopPage } from "../shop/shop-page.ts";
import { NewWebFlowPage } from "../flows/new-flow-page.ts";
import { WebFlowPage } from "../flows/flow-page.ts";
import { WebFlowsPage } from "../flows/flows-page.ts";
import { FlagsPage } from "../flags/flags-page.ts";
import { ReloadPanel } from "../flags/flags-api.ts";
import { OnboardingPage } from "../onboarding/onboarding-page.ts";
import { OverviewPage } from "../overview/overview-page.ts";
import { PurchasesPage } from "../purchases/purchases-page.ts";
import { ReportsPage } from "../reports/reports-page.ts";
import { ReviewPage } from "../review/review-page.ts";
import { RetentionPage } from "../retention/retention-page.ts";
import { TrendsPage } from "../trends/trends-page.ts";
import { AdminRoute } from "../routes.ts";
import { ContentRef, type Crumb, type PageId, Shell } from "../ui/shell.ts";
import { failedStatus, LoadingBlock } from "../ui/states.ts";
import { clockTime } from "../ui/time.ts";
import { GetMe } from "./me-api.ts";

export const AppMessage = UiSchema.TaggedEnum({
  ChangedRoute: { route: AdminRoute },
  ClickedReload: {},
  ClickedSkipToContent: {},
  CompletedFocusContent: {},
  CompletedReadClock: { at: Schema.Number },
  CompletedReload: { at: Schema.Number },
  ClickedOpenNav: {},
  ClickedCloseNav: {},
});

const ReadReloadTime = Command.make("ReadReloadTime", {}, () =>
  Clock.currentTimeMillis.pipe(Effect.map((at) => AppMessage.CompletedReload({ at }))),
);

/** How often relative times ("5 minutes ago") are redrawn. */
const CLOCK_TICK = "30 seconds";

const clockTicks = Subscription.make(
  "clock",
  Stream.tick(CLOCK_TICK).pipe(
    Stream.mapEffect(() => Clock.currentTimeMillis),
    Stream.map((at) => AppMessage.CompletedReadClock({ at })),
  ),
);

const PANEL_TITLE = "Ourio admin";
const HTTP_FORBIDDEN = 403;

const flagsHref = AdminRoute.print(AdminRoute.Flags());
const overviewHref = AdminRoute.print(AdminRoute.Overview({}));
const eventsHref = AdminRoute.print(AdminRoute.Events({}));

const experimentsHref = AdminRoute.print(AdminRoute.Experiments());
const auditHref = AdminRoute.print(AdminRoute.Audit());
const pairsHref = AdminRoute.print(AdminRoute.Pairs());
const maintenanceHref = AdminRoute.print(AdminRoute.Maintenance());
const shopHref = AdminRoute.print(AdminRoute.Shop());
const webFlowsHref = AdminRoute.print(AdminRoute.WebFlows());
const journeysHref = AdminRoute.print(AdminRoute.Journeys());

/** A path the panel doesn't draw, such as an old bookmark, opens the Overview instead. */
const toOverview = Router.replace(AdminRoute, AdminRoute.Overview({})).pipe(Command.asNoop);

const HREFS = {
  flags: flagsHref,
  overview: overviewHref,
  events: eventsHref,
  retention: AdminRoute.print(AdminRoute.Retention({})),
  features: AdminRoute.print(AdminRoute.Features({})),
  journeys: journeysHref,
  trends: AdminRoute.print(AdminRoute.Trends({})),
  experiments: experimentsHref,
  audit: auditHref,
  pairs: pairsHref,
  maintenance: maintenanceHref,
  shop: shopHref,
  "web-flows": webFlowsHref,
  purchases: AdminRoute.print(AdminRoute.Purchases()),
  reports: AdminRoute.print(AdminRoute.Reports()),
  review: AdminRoute.print(AdminRoute.Review()),
  onboarding: AdminRoute.print(AdminRoute.Onboarding()),
} as const;

const AppDef = Html.component({
  name: "App",
  props: Schema.Struct({ route: AdminRoute, now: Schema.Number }),
  model: Schema.Struct({
    route: AdminRoute,
    now: Schema.Number,
    loadedAt: Schema.Number,
    navOpen: Schema.Boolean,
  }),
  message: AppMessage,
  queries: { me: { query: GetMe, args: () => ({}) } },
});

const pageOf = (route: AdminRoute): PageId | null => {
  switch (route._tag) {
    case "Flags":
    case "Flag":
      return "flags";
    case "Overview":
      return "overview";
    case "Events":
    case "Event":
      return "events";
    case "Retention":
      return "retention";
    case "Features":
      return "features";
    case "Journeys":
    case "JourneyDraft":
    case "Journey":
      return "journeys";
    case "Trends":
      return "trends";
    case "Experiments":
    case "Experiment":
      return "experiments";
    case "Audit":
      return "audit";
    case "Pairs":
    case "Pair":
      return "pairs";
    case "Maintenance":
      return "maintenance";
    case "Shop":
    case "ShopNew":
    case "ShopItem":
      return "shop";
    case "WebFlows":
    case "WebFlowNew":
    case "WebFlow":
      return "web-flows";
    case "Purchases":
      return "purchases";
    case "Reports":
      return "reports";
    case "Review":
      return "review";
    case "Onboarding":
      return "onboarding";
    case "NotFound":
      return null;
  }
};

const crumbsOf = (route: AdminRoute): ReadonlyArray<Crumb> =>
  AdminRoute.match(route, {
    Flags: () => [{ label: "Flags" }],
    Flag: ({ params }) => [{ label: "Flags", href: flagsHref }, { label: params.key }],
    Overview: () => [{ label: "Overview" }],
    Events: () => [{ label: "In the app" }],
    Retention: () => [{ label: "Retention" }],
    Features: () => [{ label: "Feature usage" }],
    Journeys: () => [{ label: "Journeys" }],
    JourneyDraft: () => [{ label: "Journeys", href: journeysHref }, { label: "Draft" }],
    Journey: ({ params }) => [{ label: "Journeys", href: journeysHref }, { label: params.id }],
    Trends: () => [{ label: "Trends" }],
    Event: ({ params, search }) => [
      { label: "In the app", href: AdminRoute.print(AdminRoute.Events({ search })) },
      { label: params.name },
    ],
    Experiments: () => [{ label: "Experiments" }],
    Experiment: ({ params }) => [
      { label: "Experiments", href: experimentsHref },
      { label: params.key },
    ],
    Audit: () => [{ label: "Audit log" }],
    Pairs: () => [{ label: "Pairs" }],
    Maintenance: () => [{ label: "Maintenance" }],
    Shop: () => [{ label: "Shop" }],
    ShopNew: () => [{ label: "Shop", href: shopHref }, { label: "New item" }],
    ShopItem: ({ params }) => [{ label: "Shop", href: shopHref }, { label: params.id }],
    WebFlows: () => [{ label: "Web flows" }],
    WebFlowNew: () => [{ label: "Web flows", href: webFlowsHref }, { label: "New flow" }],
    WebFlow: ({ params }) => [{ label: "Web flows", href: webFlowsHref }, { label: params.slug }],
    Purchases: () => [{ label: "Purchases" }],
    Reports: () => [{ label: "Reports" }],
    Review: () => [{ label: "App Review" }],
    Onboarding: () => [{ label: "Onboarding" }],
    Pair: ({ params }) => [{ label: "Pairs", href: pairsHref }, { label: params.pairId }],
    NotFound: () => [{ label: "Overview" }],
  });

export const App = AppDef.make({
  init: ($) => {
    const first = $.set({
      route: $.props.route,
      now: $.props.now,
      loadedAt: $.props.now,
      navOpen: false,
    });
    return $.props.route._tag === "NotFound" ? first.run(toOverview) : first;
  },
  update: {
    ChangedRoute: ($, { route }) =>
      route._tag === "NotFound" ? $.run(toOverview) : $.evolve({ route, navOpen: false }),
    ClickedReload: ($) => $.run(ReloadPanel.make()).run(ReadReloadTime.make({})),
    CompletedReadClock: ($, { at }) => $.evolve({ now: at }),
    CompletedReload: ($, { at }) => $.evolve({ now: at, loadedAt: at }),
    ClickedSkipToContent: ($) =>
      $.run(HtmlCommand.focus(ContentRef, () => AppMessage.CompletedFocusContent())),
    CompletedFocusContent: ($) => $.model,
    ClickedOpenNav: ($) => $.evolve({ navOpen: true }),
    ClickedCloseNav: ($) => $.evolve({ navOpen: false }),
  },
  subscriptions: ({ model }) => [
    Router.subscription(AdminRoute, model.route, (route) => AppMessage.ChangedRoute({ route })),
    clockTicks,
  ],
  head: ({ model }) => [Head.title(`${crumbsOf(model.route).at(-1)?.label} · ${PANEL_TITLE}`)],
  view: (h, { route, now, loadedAt, navOpen }) => {
    const me = h.queries.me;
    const page = AdminRoute.match(route, {
      Flags: () => FlagsPage(h, { props: { now } }),
      Flag: ({ params }) => FlagPage(h, { key: params.key, props: { flagKey: params.key, now } }),
      Overview: (overview) => OverviewPage(h, { key: "overview", props: { route: overview } }),
      Events: (events) => EventsPage(h, { key: "events", props: { route: events } }),
      Retention: (retention) => RetentionPage(h, { key: "retention", props: { route: retention } }),
      Features: (features) => FeaturesPage(h, { key: "features", props: { route: features } }),
      Journeys: () => JourneysPage(h, { key: "journeys", props: {} }),
      JourneyDraft: (draft) => JourneyPage(h, { key: "journey-draft", props: { route: draft } }),
      Journey: (journey) =>
        JourneyPage(h, { key: `journey:${journey.params.id}`, props: { route: journey } }),
      Trends: (trends) => TrendsPage(h, { key: "trends", props: { route: trends } }),
      Event: (event) =>
        EventPage(h, { key: `event:${event.params.name}`, props: { route: event } }),
      Experiments: () => ExperimentsPage(h, { props: { now } }),
      Experiment: ({ params }) =>
        ExperimentPage(h, { key: params.key, props: { experimentKey: params.key, now } }),
      Audit: () => AuditPage(h, { props: { now } }),
      Maintenance: () => MaintenancePage(h, { props: { now } }),
      WebFlows: () => WebFlowsPage(h, { props: { now } }),
      WebFlowNew: () => NewWebFlowPage(h, { key: "new", props: { now } }),
      WebFlow: (flow) => WebFlowPage(h, { key: flow.params.slug, props: { route: flow, now } }),
      Purchases: () => PurchasesPage(h, { props: { now } }),
      Reports: () => ReportsPage(h, { props: { now } }),
      Review: () => ReviewPage(h, { props: { now } }),
      Onboarding: () => OnboardingPage(h, { props: { now } }),
      Pairs: () => PairsPage(h, { key: "", props: { pairId: null, now } }),
      Shop: () => ShopPage(h, { props: { now } }),
      ShopNew: () => ShopItemPage(h, { key: "new", props: { id: null, now } }),
      ShopItem: ({ params }) => ShopItemPage(h, { key: params.id, props: { id: params.id, now } }),
      Pair: ({ params }) =>
        PairsPage(h, { key: params.pairId, props: { pairId: params.pairId, now } }),
      NotFound: () => LoadingBlock(h, "Opening the Overview"),
    });

    return Shell(h, {
      current: pageOf(route),
      hrefs: HREFS,
      environment: AsyncResult.isSuccess(me)
        ? me.value.environment
        : AsyncResult.isFailure(me)
          ? "unknown"
          : null,
      email: AsyncResult.isSuccess(me)
        ? me.value.email
        : AsyncResult.isFailure(me)
          ? failedStatus(me) === HTTP_FORBIDDEN
            ? "Not authorised through Cloudflare Access"
            : "Signed-in email unavailable"
          : null,
      loadedAt: `Loaded ${clockTime(loadedAt)}`,
      crumbs: crumbsOf(route),
      navOpen,
      reloading: h.isRunning(ReloadPanel),
      onOpenNav: AppMessage.ClickedOpenNav(),
      onCloseNav: AppMessage.ClickedCloseNav(),
      onReload: AppMessage.ClickedReload(),
      onSkipToContent: AppMessage.ClickedSkipToContent(),
      children: [page],
    });
  },
});
