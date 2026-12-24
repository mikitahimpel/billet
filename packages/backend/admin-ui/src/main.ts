import { Router } from "@effect/ui";
import { BrowserHost, BrowserRouter } from "@effect/ui/html";
import { Clock, Effect, Layer } from "effect";
import { FetchHttpClient } from "effect/http";
import { GetAppEvents } from "./events/events-api.ts";
import { GetFeatures } from "./features/features-api.ts";
import { GetFunnel, ListSavedFunnels } from "./funnels/funnels-api.ts";
import { DeleteFunnel, SaveFunnel } from "./funnels/funnels-page.ts";
import { ListAudit } from "./audit/audit-api.ts";
import { RunExperimentAction } from "./experiments/experiment-page.ts";
import { ListExperiments } from "./experiments/experiments-api.ts";
import { SaveFlag } from "./flags/flag-editor.ts";
import { GetStatus, StatusHistory } from "./maintenance/status-api.ts";
import { SaveStatus } from "./maintenance/status-editor.ts";
import { SetPairOverride } from "./pairs/pair-detail.ts";
import { GetPair } from "./pairs/pairs-api.ts";
import { ListShopItems, ShopHistory } from "./shop/shop-api.ts";
import { SaveShopItem, UploadShopArt } from "./shop/shop-editor.ts";
import { MoveShopItems } from "./shop/shop-page.ts";
import { WriteFlow } from "./flows/draft-editor.ts";
import { GetFlow, GetFlowCounts, GetFlowHistory, ListFlows } from "./flows/flows-api.ts";
import { ChangeLive } from "./flows/live-panel.ts";
import { FlagHistory, ListFlags, ReloadPanel } from "./flags/flags-api.ts";
import { GetOnboarding } from "./onboarding/onboarding-api.ts";
import { GetOverview } from "./overview/overview-api.ts";
import { GetPurchases } from "./purchases/purchases-api.ts";
import { GetReports } from "./reports/reports-api.ts";
import { GetReview } from "./review/review-api.ts";
import { IssueReviewCode, RunReviewAction } from "./review/review-page.ts";
import { GetRetention } from "./retention/retention-api.ts";
import { AdminRoute } from "./routes.ts";
import { GetTrends } from "./trends/trends-api.ts";
import { App } from "./shell/app.ts";
import { AdminClient } from "./ui/admin-client.ts";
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
  GetFunnel.layer,
  ListSavedFunnels.layer,
  SaveFunnel.layer,
  DeleteFunnel.layer,
  GetTrends.layer,
  ListExperiments.layer,
  RunExperimentAction.layer,
  ListAudit.layer,
  StatusHistory.layer,
  GetPair.layer,
  SetPairOverride.layer,
  GetStatus.layer,
  SaveStatus.layer,
  ListShopItems.layer,
  ShopHistory.layer,
  MoveShopItems.layer,
  SaveShopItem.layer,
  UploadShopArt.layer,
  ListFlows.layer,
  GetFlow.layer,
  GetFlowCounts.layer,
  GetFlowHistory.layer,
  WriteFlow.layer,
  ChangeLive.layer,
  GetPurchases.layer,
  GetReports.layer,
  GetReview.layer,
  IssueReviewCode.layer,
  RunReviewAction.layer,
  GetOnboarding.layer,
);

const Main = BrowserHost.mount(App, props, root).pipe(
  // The Router's own announcer hides itself with a `style` attribute, which the Worker's CSP
  // (style-src 'self') refuses; the shell announces each page instead.
  Layer.provide(BrowserRouter.layer({ routes: AdminRoute, announce: false })),
  Layer.provide(Services),
  Layer.provide(AdminClient.layerAt(location.origin)),
  Layer.provide(FetchHttpClient.layer),
);

Layer.launch(Main).pipe(Effect.runFork);
