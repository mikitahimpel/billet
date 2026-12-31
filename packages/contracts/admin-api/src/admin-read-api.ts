import { HttpApi, HttpApiEndpoint, HttpApiGroup, OpenApi } from "effect/http-api";
import {
  FeaturesQuery,
  FeatureUsage,
  Overview,
  OverviewQuery,
  RetentionGrid,
  RetentionQuery,
} from "./analytics.ts";
import { EconomyQuery, EconomyReport } from "./economy.ts";
import { NotFound, Refused, Unavailable } from "./errors.ts";
import { ExperimentList, FlagHistory, FlagHistoryQuery, FlagList } from "./experiments.ts";
import {
  DraftJourneyQuery,
  JourneyList,
  JourneyParams,
  JourneyQuery,
  JourneyReport,
} from "./journeys.ts";
import {
  OnboardingStats,
  Purchases,
  PurchasesQuery,
  StatusHistory,
  StatusHistoryQuery,
  StoredAppStatus,
} from "./operations.ts";
import { PairDetail, PairParams } from "./pairs.ts";
import { ShopHistory, ShopHistoryQuery, ShopItems } from "./shop.ts";
import { TrendQuery, Trends } from "./trends.ts";

/** Where the read API is served: the panel's routes, for a person, and the agents'. */
export const panelApiPrefix = "/admin/api";
export const agentApiPrefix = "/admin/api/agent";

const describe = (description: string) => OpenApi.annotations({ description });

export class AnalyticsGroup extends HttpApiGroup.make("analytics").add(
  HttpApiEndpoint.get("overview", "/overview", {
    query: OverviewQuery,
    success: Overview,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Daily and weekly active, new pairs, completion, D1/D7, the funnel")),
  HttpApiEndpoint.get("retention", "/retention", {
    query: RetentionQuery,
    success: RetentionGrid,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Pairs by the week they formed, active on day 1 to 60")),
  HttpApiEndpoint.get("journeys", "/journeys", {
    success: JourneyList,
  }).annotateMerge(describe("Every journey in the catalog, and the event names a step may be")),
  HttpApiEndpoint.get("journey", "/journeys/:id", {
    params: JourneyParams,
    query: JourneyQuery,
    success: JourneyReport,
    error: [Unavailable, Refused, NotFound],
  }).annotateMerge(describe("One journey's funnel: steps, conversion, median times, breakdown")),
  HttpApiEndpoint.get("draftJourney", "/journey-draft", {
    query: DraftJourneyQuery,
    success: JourneyReport,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("A journey not in the catalog yet, given as JSON, counted the same")),
  HttpApiEndpoint.get("trends", "/trends", {
    query: TrendQuery.fields,
    success: Trends,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("One event over time")),
  HttpApiEndpoint.get("features", "/features", {
    query: FeaturesQuery,
    success: FeatureUsage,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Share of active pairs that used each feature")),
) {}

export class ExperimentsGroup extends HttpApiGroup.make("experiments").add(
  HttpApiEndpoint.get("experiments", "/experiments", {
    success: ExperimentList,
    error: Unavailable,
  }).annotateMerge(describe("Experiments with per-variant results and a verdict")),
  HttpApiEndpoint.get("flags", "/flags", {
    success: FlagList,
    error: Unavailable,
  }).annotateMerge(describe("Every experiment and remote flag with its configuration")),
  HttpApiEndpoint.get("flagHistory", "/flag-history", {
    query: FlagHistoryQuery,
    success: FlagHistory,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Changes to flags and overrides, newest first")),
) {}

export class PairsGroup extends HttpApiGroup.make("pairs").add(
  HttpApiEndpoint.get("pair", "/pairs/:pairId", {
    params: PairParams,
    success: PairDetail,
    error: [NotFound, Unavailable, Refused],
  }).annotateMerge(describe("One pair by id: members, variants, overrides, event counts")),
) {}

export class OperationsGroup extends HttpApiGroup.make("operations").add(
  HttpApiEndpoint.get("status", "/status", {
    success: StoredAppStatus,
    error: Unavailable,
  }).annotateMerge(describe("Maintenance, minimum build, notice and analytics switch")),
  HttpApiEndpoint.get("statusHistory", "/status-history", {
    query: StatusHistoryQuery,
    success: StatusHistory,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Status changes, newest first")),
  HttpApiEndpoint.get("purchases", "/purchases", {
    query: PurchasesQuery,
    success: Purchases,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Coin-pack purchases, the coin ledger, App Store notifications")),
  HttpApiEndpoint.get("economy", "/economy", {
    query: EconomyQuery,
    success: EconomyReport,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Coins minted and spent, balances, hoarding, cap hit rate")),
  HttpApiEndpoint.get("onboarding", "/onboarding", {
    success: OnboardingStats,
    error: Unavailable,
  }).annotateMerge(describe("Answers and skips per onboarding step")),
) {}

export class ShopGroup extends HttpApiGroup.make("shop").add(
  HttpApiEndpoint.get("items", "/shop-items", {
    success: ShopItems,
    error: Unavailable,
  }).annotateMerge(describe("Every shop item, active or not")),
  HttpApiEndpoint.get("history", "/shop-history", {
    query: ShopHistoryQuery,
    success: ShopHistory,
    error: [Unavailable, Refused],
  }).annotateMerge(describe("Shop changes, newest first")),
) {}

/** Paths are relative: the Worker serves it under both prefixes, and a client prepends one. */
export class AdminReadApi extends HttpApi.make("admin-read")
  .add(AnalyticsGroup)
  .add(ExperimentsGroup)
  .add(PairsGroup)
  .add(OperationsGroup)
  .add(ShopGroup) {}
