import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Clock, Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { FlagPage } from "../flags/flag-page.ts";
import { FlagsPage } from "../flags/flags-page.ts";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, oldPanel } from "../routes.ts";
import { GetMe } from "./me-api.ts";

export const AppMessage = UiSchema.TaggedEnum({
  ChangedRoute: { route: AdminRoute },
  ClickedReload: {},
  CompletedReadClock: { at: Schema.Number },
});

const ReadClock = Command.make("ReadClock", {}, () =>
  Clock.currentTimeMillis.pipe(Effect.map((at) => AppMessage.CompletedReadClock({ at }))),
);

/** The old panel's pages, in its order, until each is ported. */
const OLD_PAGES: ReadonlyArray<readonly [string, string]> = [
  ["Overview", "overview"],
  ["In the app", "events"],
  ["Retention", "retention"],
  ["Funnels", "funnels"],
  ["Trends", "trends"],
  ["Feature usage", "features"],
  ["Experiments", "experiments"],
  ["Pairs", "pairs"],
  ["Maintenance", "maintenance"],
  ["Shop", "shop"],
  ["Purchases", "purchases"],
  ["Audit log", "audit"],
];

const AppDef = Html.component({
  name: "App",
  props: Schema.Struct({ route: AdminRoute, now: Schema.Number }),
  model: Schema.Struct({ route: AdminRoute, now: Schema.Number }),
  message: AppMessage,
  queries: { me: { query: GetMe, args: () => ({}) } },
});

/** `DEV` in amber, `PROD` in red, anything else as it is named. */
const stageBadge = AppDef.fragment((h, environment: string) =>
  h.span
    .class("stage", environment === "prod" ? "prod" : environment === "dev" ? "dev" : "other")
    .children(environment.toUpperCase()),
);

export const App = AppDef.make({
  init: ($) => ({ route: $.props.route, now: $.props.now }),
  update: {
    ChangedRoute: ($, { route }) => $.evolve({ route }),
    ClickedReload: ($) => $.run(ReloadPanel.make()).run(ReadClock.make({})),
    CompletedReadClock: ($, { at }) => $.evolve({ now: at }),
  },
  subscriptions: ({ model }) => [
    Router.subscription(AdminRoute, model.route, (route) => AppMessage.ChangedRoute({ route })),
  ],
  view: (h, { route, now }) => {
    const me = h.queries.me;
    const page = AdminRoute.match(route, {
      Flags: () => FlagsPage(h, { props: { now } }),
      Flag: ({ params }) => FlagPage(h, { key: params.key, props: { flagKey: params.key, now } }),
      NotFound: () =>
        h.div.children(
          h.h1.children("Not here yet"),
          h.p.children(
            "This page is still in the old panel. ",
            h.a.attr("href", oldPanel()).children("Open the old panel"),
          ),
        ),
    });
    const onFlags = route._tag === "Flags" || route._tag === "Flag";

    return h.div.class("shell").children(
      h.nav
        .class("sidebar")
        .attr("aria-label", "Pages")
        .children(
          h.strong.class("brand").children("billet admin"),
          h.a
            .attr("href", AdminRoute.print(AdminRoute.Flags()))
            .attr("aria-current", onFlags ? "page" : "false")
            .children("Flags"),
          h.p.class("sidebar-note").children("In the old panel"),
          OLD_PAGES.map(([label, hash]) =>
            h.a.key(hash).class("old").attr("href", oldPanel(hash)).children(label),
          ),
        ),
      h.div
        .class("main")
        .children(
          h.header
            .class("topbar")
            .children(
              AsyncResult.isSuccess(me) && stageBadge(h, me.value.environment),
              h.button
                .attr("type", "button")
                .class("quiet")
                .disabled(h.isRunning(ReloadPanel))
                .on("click", AppMessage.ClickedReload())
                .children("Reload"),
              h.span.class("spacer"),
              AsyncResult.isSuccess(me) && h.span.class("sub").children(me.value.email),
            ),
          h.main.children(page),
        ),
    );
  },
});
