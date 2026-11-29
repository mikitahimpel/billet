import { Router } from "@effect/ui";
import { BrowserHost, BrowserRouter } from "@effect/ui/html";
import { Effect, Layer } from "effect";
import { FetchHttpClient } from "effect/http";
import { App } from "./app.ts";
import { SaveFlag } from "./flag-editor.ts";
import { ListFlags } from "./flags-api.ts";
import { AdminRoute } from "./routes.ts";
import "./styles.css";

const root = document.getElementById("app");
if (root === null) throw new Error("index.html has no #app");

const Main = BrowserHost.mount(App, Router.props(AdminRoute), root).pipe(
  Layer.provide(BrowserRouter.layer({ routes: AdminRoute })),
  Layer.provide(Layer.mergeAll(ListFlags.layer, SaveFlag.layer)),
  Layer.provide(FetchHttpClient.layer),
);

Layer.launch(Main).pipe(Effect.runFork);
