import { Schema } from "effect";
import { HttpApi, HttpApiEndpoint, HttpApiGroup, HttpApiSchema, OpenApi } from "effect/http-api";
import { Flow } from "@billet/contracts-flows/flow";
import { OverviewQuery } from "./analytics.ts";
import { Conflict, Exists, NotFound, Refused, TooLarge, Unavailable } from "./errors.ts";
import { FlagItem } from "./experiments.ts";
import {
  CreateFlow,
  FlowCounts,
  FlowCountsQuery,
  FlowDetail,
  FlowHasProblems,
  FlowHistory,
  FlowHistoryQuery,
  FlowList,
  FlowParams,
  FlowSummary,
  FlowVersionParams,
  PublishFlow,
  RollbackFlow,
  SavedDraft,
  SaveFlowDraft,
  SetLiveFlow,
  StoredFlowVersion,
} from "./flows.ts";
import { SavedFunnel } from "./funnel.ts";
import { StoredAppStatus } from "./operations.ts";
import {
  AppEvents,
  CreateShopItem,
  ExpectedVersion,
  ExperimentActionParams,
  FlagParams,
  FunnelParams,
  Me,
  OverrideParams,
  Reports,
  ReportsQuery,
  SaveFlag,
  SaveFunnel,
  SaveShopItem,
  SaveStatus,
  SetOverride,
  ShopArtKey,
  ShopItemParams,
  ShopOrder,
} from "./panel.ts";
import { IssuedReviewCode, IssueReviewCode, ReviewStatus } from "./review.ts";
import { AdminShopItem, ShopItems } from "./shop.ts";

const describe = (description: string) => OpenApi.annotations({ description });

const created = <S extends Schema.Top>(schema: S) => schema.pipe(HttpApiSchema.status(201));

/** The picture types the app can show; the Worker also checks the bytes. */
const shopArtTypes = ["image/webp", "image/png", "image/jpeg"] as const;
const ShopArtBytes = shopArtTypes.map((contentType) =>
  Schema.Uint8Array.pipe(HttpApiSchema.asUint8Array({ contentType })),
);

export class SessionGroup extends HttpApiGroup.make("session").add(
  HttpApiEndpoint.get("me", "/me", { success: Me }).annotateMerge(
    describe("Who is signed in through Access, and the stage"),
  ),
) {}

export class InsightsGroup extends HttpApiGroup.make("insights").add(
  HttpApiEndpoint.get("appEvents", "/app-events", {
    query: OverviewQuery,
    success: AppEvents,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Every event: counts, pairs, people, most chosen, hint rates")),
  HttpApiEndpoint.get("reports", "/reports", {
    query: ReportsQuery,
    success: Reports,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Partner reports, newest first, with what the reporter typed")),
) {}

export class FlagWritesGroup extends HttpApiGroup.make("flagWrites").add(
  HttpApiEndpoint.put("saveFlag", "/flags/:key", {
    params: FlagParams,
    payload: SaveFlag,
    success: FlagItem,
    error: [NotFound, Conflict, Refused, Unavailable],
  }).annotateMerge(describe("Save a flag's configuration against the version read")),
  HttpApiEndpoint.post("experimentAction", "/experiments/:key/:action", {
    params: ExperimentActionParams,
    payload: ExpectedVersion,
    success: FlagItem,
    error: [NotFound, Conflict, Refused, Unavailable],
  }).annotateMerge(describe("Start, stop, kill or unkill an experiment")),
  HttpApiEndpoint.put("setOverride", "/pairs/:pairId/overrides/:key", {
    params: OverrideParams,
    payload: SetOverride,
    success: HttpApiSchema.NoContent,
    error: [NotFound, Refused, Unavailable],
  }).annotateMerge(describe("Force a variant on one pair, for testing")),
  HttpApiEndpoint.delete("clearOverride", "/pairs/:pairId/overrides/:key", {
    params: OverrideParams,
    success: HttpApiSchema.NoContent,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("Clear a pair's override")),
) {}

export class FunnelWritesGroup extends HttpApiGroup.make("funnelWrites").add(
  HttpApiEndpoint.post("saveFunnel", "/funnels", {
    payload: SaveFunnel,
    success: created(SavedFunnel),
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Save a funnel under a name")),
  HttpApiEndpoint.delete("deleteFunnel", "/funnels/:id", {
    params: FunnelParams,
    success: HttpApiSchema.NoContent,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("Delete a saved funnel")),
) {}

export class StatusWritesGroup extends HttpApiGroup.make("statusWrites").add(
  HttpApiEndpoint.put("saveStatus", "/status", {
    payload: SaveStatus,
    success: StoredAppStatus,
    error: [Conflict, Unavailable, Refused],
  }).annotateMerge(describe("Save maintenance, the minimum build and the notice")),
) {}

export class ShopWritesGroup extends HttpApiGroup.make("shopWrites").add(
  HttpApiEndpoint.post("createItem", "/shop-items", {
    payload: CreateShopItem,
    success: created(AdminShopItem),
    error: [Exists, Refused, Unavailable],
  }).annotateMerge(describe("Add a shop item")),
  HttpApiEndpoint.put("saveItem", "/shop-items/:id", {
    params: ShopItemParams,
    payload: SaveShopItem,
    success: AdminShopItem,
    error: [NotFound, Conflict, Refused, Unavailable],
  }).annotateMerge(describe("Save a shop item against the version read")),
  HttpApiEndpoint.put("order", "/shop-order", {
    payload: ShopOrder,
    success: ShopItems,
    error: [Refused, Unavailable],
  }).annotateMerge(describe("Set the shelf order")),
  HttpApiEndpoint.post("uploadArt", "/shop-art", {
    payload: ShopArtBytes,
    success: created(ShopArtKey),
    error: [Refused, TooLarge, Unavailable],
  }).annotateMerge(describe("Upload an item's picture: WebP, PNG or JPEG of at most 1 MiB")),
) {}

export class FlowsGroup extends HttpApiGroup.make("flows").add(
  HttpApiEndpoint.get("list", "/flows", { success: FlowList, error: Unavailable }).annotateMerge(
    describe("Every web flow"),
  ),
  HttpApiEndpoint.post("create", "/flows", {
    payload: CreateFlow,
    success: created(SavedDraft),
    error: [Exists, Refused, Unavailable],
  }).annotateMerge(describe("Create a flow with its first draft")),
  HttpApiEndpoint.get("detail", "/flows/:slug", {
    params: FlowParams,
    success: FlowDetail,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("A flow, its draft with problems, and its versions")),
  HttpApiEndpoint.get("draft", "/flows/:slug/draft", {
    params: FlowParams,
    success: Flow,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("The definition the editor opens, for the preview")),
  HttpApiEndpoint.put("saveDraft", "/flows/:slug/draft", {
    params: FlowParams,
    payload: SaveFlowDraft,
    success: SavedDraft,
    error: [NotFound, Conflict, Refused, Unavailable],
  }).annotateMerge(describe("Save the draft against the revision read")),
  HttpApiEndpoint.post("publish", "/flows/:slug/publish", {
    params: FlowParams,
    payload: PublishFlow,
    success: FlowSummary,
    error: [NotFound, Conflict, Refused, FlowHasProblems, Unavailable],
  }).annotateMerge(describe("Publish the draft as a new version")),
  HttpApiEndpoint.post("rollback", "/flows/:slug/rollback", {
    params: FlowParams,
    payload: RollbackFlow,
    success: FlowSummary,
    error: [NotFound, Conflict, Refused, Unavailable],
  }).annotateMerge(describe("Make a published version the only live one")),
  HttpApiEndpoint.put("setLive", "/flows/:slug/live", {
    params: FlowParams,
    payload: SetLiveFlow,
    success: FlowSummary,
    error: [NotFound, Conflict, Refused, Unavailable],
  }).annotateMerge(describe("Split visitors between published versions")),
  HttpApiEndpoint.get("version", "/flows/:slug/versions/:version", {
    params: FlowVersionParams,
    success: StoredFlowVersion,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("One version's definition")),
  HttpApiEndpoint.get("counts", "/flows/:slug/counts", {
    params: FlowParams,
    query: FlowCountsQuery,
    success: FlowCounts,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("Step counts per version and event")),
  HttpApiEndpoint.get("history", "/flow-history", {
    query: FlowHistoryQuery,
    success: FlowHistory,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Changes to flows, newest first")),
) {}

export class ReviewGroup extends HttpApiGroup.make("review").add(
  HttpApiEndpoint.get("status", "/review", {
    success: ReviewStatus,
    error: Unavailable,
  }).annotateMerge(describe("The App Review partner, its codes and their history")),
  HttpApiEndpoint.post("issue", "/review/code", {
    payload: IssueReviewCode,
    success: created(IssuedReviewCode),
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Make a review code; it is shown only in this answer")),
  HttpApiEndpoint.post("revoke", "/review/revoke", {
    success: HttpApiSchema.NoContent,
    error: Unavailable,
  }).annotateMerge(describe("Revoke every live code")),
  HttpApiEndpoint.post("wipe", "/review/wipe", {
    success: HttpApiSchema.NoContent,
    error: Unavailable,
  }).annotateMerge(describe("Unpair the reviewer and wipe the review pair's data")),
) {}

/**
 * What only a person may do, under `/admin/api` beside `AdminReadApi`. Every change is saved
 * with the Access email.
 */
export class AdminPanelApi extends HttpApi.make("admin-panel")
  .add(SessionGroup)
  .add(InsightsGroup)
  .add(FlagWritesGroup)
  .add(FunnelWritesGroup)
  .add(StatusWritesGroup)
  .add(ShopWritesGroup)
  .add(FlowsGroup)
  .add(ReviewGroup) {}
