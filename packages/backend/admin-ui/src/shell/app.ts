import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Clock, Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { AuditPage } from "../audit/audit-page.ts";
import { ExperimentPage } from "../experiments/experiment-page.ts";
import { ExperimentsPage } from "../experiments/experiments-page.ts";
import { FlagPage } from "../flags/flag-page.ts";
import { MaintenancePage } from "../maintenance/maintenance-page.ts";
import { PairsPage } from "../pairs/pairs-page.ts";
import { FlagsPage } from "../flags/flags-page.ts";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, oldPanel } from "../routes.ts";
import { type Crumb, type PageId, Shell } from "../ui/shell.ts";
import { EmptyState } from "../ui/states.ts";
import { clockTime } from "../ui/time.ts";
import { GetMe } from "./me-api.ts";

export const AppMessage = UiSchema.TaggedEnum({
  ChangedRoute: { route: AdminRoute },
  ClickedReload: {},
  CompletedReadClock: { at: Schema.Number },
  ClickedOpenNav: {},
  ClickedCloseNav: {},
});

const ReadClock = Command.make("ReadClock", {}, () =>
  Clock.currentTimeMillis.pipe(Effect.map((at) => AppMessage.CompletedReadClock({ at }))),
);

const flagsHref = AdminRoute.print(AdminRoute.Flags());
const experimentsHref = AdminRoute.print(AdminRoute.Experiments());
const auditHref = AdminRoute.print(AdminRoute.Audit());
const pairsHref = AdminRoute.print(AdminRoute.Pairs());
const maintenanceHref = AdminRoute.print(AdminRoute.Maintenance());

const AppDef = Html.component({
  name: "App",
  props: Schema.Struct({ route: AdminRoute, now: Schema.Number }),
  model: Schema.Struct({ route: AdminRoute, now: Schema.Number, navOpen: Schema.Boolean }),
  message: AppMessage,
  queries: { me: { query: GetMe, args: () => ({}) } },
});

const pageOf = (route: AdminRoute): PageId | null => {
  switch (route._tag) {
    case "Flags":
    case "Flag":
      return "flags";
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
    case "NotFound":
      return null;
  }
};

const crumbsOf = (route: AdminRoute): ReadonlyArray<Crumb> =>
  AdminRoute.match(route, {
    Flags: () => [{ label: "Flags" }],
    Flag: ({ params }) => [{ label: "Flags", href: flagsHref }, { label: params.key }],
    Experiments: () => [{ label: "Experiments" }],
    Experiment: ({ params }) => [
      { label: "Experiments", href: experimentsHref },
      { label: params.key },
    ],
    Audit: () => [{ label: "Audit log" }],
    Pairs: () => [{ label: "Pairs" }],
    Maintenance: () => [{ label: "Maintenance" }],
    Pair: ({ params }) => [{ label: "Pairs", href: pairsHref }, { label: params.pairId }],
    NotFound: () => [{ label: "Not here yet" }],
  });

export const App = AppDef.make({
  init: ($) => ({ route: $.props.route, now: $.props.now, navOpen: false }),
  update: {
    ChangedRoute: ($, { route }) => $.evolve({ route, navOpen: false }),
    ClickedReload: ($) => $.run(ReloadPanel.make()).run(ReadClock.make({})),
    CompletedReadClock: ($, { at }) => $.evolve({ now: at }),
    ClickedOpenNav: ($) => $.evolve({ navOpen: true }),
    ClickedCloseNav: ($) => $.evolve({ navOpen: false }),
  },
  subscriptions: ({ model }) => [
    Router.subscription(AdminRoute, model.route, (route) => AppMessage.ChangedRoute({ route })),
  ],
  view: (h, { route, now, navOpen }) => {
    const me = h.queries.me;
    const page = AdminRoute.match(route, {
      Flags: () => FlagsPage(h, { props: { now } }),
      Flag: ({ params }) => FlagPage(h, { key: params.key, props: { flagKey: params.key, now } }),
      Experiments: () => ExperimentsPage(h, { props: { now } }),
      Experiment: ({ params }) =>
        ExperimentPage(h, { key: params.key, props: { experimentKey: params.key, now } }),
      Audit: () => AuditPage(h, { props: { now } }),
      Maintenance: () => MaintenancePage(h, { props: { now } }),
      Pairs: () => PairsPage(h, { key: "", props: { pairId: null, now } }),
      Pair: ({ params }) =>
        PairsPage(h, { key: params.pairId, props: { pairId: params.pairId, now } }),
      NotFound: () =>
        EmptyState(h, {
          icon: "inbox",
          title: "Not here yet",
          body: "This page is still in the old panel.",
          boxed: true,
          actions: [h.a.class("button").attr("href", oldPanel()).children("Open the old panel")],
        }),
    });

    return Shell(h, {
      current: pageOf(route),
      ported: {
        flags: flagsHref,
        experiments: experimentsHref,
        audit: auditHref,
        pairs: pairsHref,
        maintenance: maintenanceHref,
      },
      environment: AsyncResult.isSuccess(me) ? me.value.environment : null,
      email: AsyncResult.isSuccess(me) ? me.value.email : null,
      loadedAt: `Loaded ${clockTime(now)}`,
      crumbs: crumbsOf(route),
      navOpen,
      reloading: h.isRunning(ReloadPanel),
      onOpenNav: AppMessage.ClickedOpenNav(),
      onCloseNav: AppMessage.ClickedCloseNav(),
      onReload: AppMessage.ClickedReload(),
      children: [page],
    });
  },
});
