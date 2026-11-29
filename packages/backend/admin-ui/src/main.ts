import { Router } from "@effect/ui";
import { BrowserHost, BrowserRouter } from "@effect/ui/html";
import { Clock, Effect, Layer } from "effect";
import { FetchHttpClient } from "effect/http";
import { GetAppEvents } from "./events/events-api.ts";
import { GetFeatures } from "./features/features-api.ts";
import { SaveFlag } from "./flags/flag-editor.ts";
import { FlagHistory, ListFlags, ReloadPanel } from "./flags/flags-api.ts";
import { GetOverview } from "./overview/overview-api.ts";
import { GetRetention } from "./retention/retention-api.ts";
import { AdminRoute } from "./routes.ts";
import { App } from "./shell/app.ts";
import { GetMe } from "./shell/me-api.ts";
import "./styles.css";

const root = document.getElementById("app");
if (root === null) throw new Error("index.html has no #app");

const props = Effect.zipWith(Router.props(AdminRoute), Clock.currentTimeMillis, (route, now) => ({
  ...route,
  now,
}));

const Services = Layer.mergeAll(
  GetMe.layer,
  ListFlags.layer,
  FlagHistory.layer,
  ReloadPanel.layer,
  SaveFlag.layer,
  GetOverview.layer,
  GetAppEvents.layer,
  GetRetention.layer,
  GetFeatures.layer,
);

const Main = BrowserHost.mount(App, props, root).pipe(
  Layer.provide(BrowserRouter.layer({ routes: AdminRoute })),
  Layer.provide(Services),
  Layer.provide(FetchHttpClient.layer),
);

Layer.launch(Main).pipe(Effect.runFork);
