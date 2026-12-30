import { Console, Context, Effect, Option } from "effect";
import { Argument, Command, Flag } from "effect/cli";
import { OpenApi } from "effect/http-api";
import { AdminReadApi } from "@billet/contracts-admin-api/admin-read-api";
import { DayRange } from "@billet/contracts-admin-api/analytics";
import { JourneyRange } from "@billet/contracts-admin-api/journeys";
import { PairId } from "@billet/contracts-domain/pair-id";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import {
  TrendInterval,
  TrendMetric,
  TrendRange,
  TrendSplit,
} from "@billet/contracts-admin-api/trends";
import { AdminConnection, type AdminReadClient } from "./connection.ts";
import { asUserError } from "./failures.ts";
import { report } from "./report.ts";

const { groups } = AdminReadApi;

const descriptionOf = (endpoint: { readonly annotations: Context.Context<never> }) =>
  Option.getOrElse(Context.getOption(endpoint.annotations, OpenApi.Description), () => "");

/** Prints the answer as JSON, exactly as the contract decodes it. */
const answer = <A, E>(request: (client: AdminReadClient) => Effect.Effect<A, E>) =>
  Effect.gen(function* () {
    const connection = yield* AdminConnection;
    const client = yield* connection.client;
    const value = yield* request(client).pipe(Effect.mapError(asUserError));
    yield* Console.log(JSON.stringify(value, null, 2));
  });

const optional = Option.getOrUndefined;

const experimentFlag = (name: string, description: string) =>
  Flag.String(name).pipe(Flag.withDescription(description), Flag.optional);

const limitFlag = (maximum: number, fallback: number) =>
  Flag.Int("limit").pipe(
    Flag.withDescription(`How many, 1 to ${maximum} (the Worker sends ${fallback} without it)`),
    Flag.optional,
  );

const analytics = groups.analytics.endpoints;

const overview = Command.make(
  "overview",
  {
    days: Flag.Literals("days", DayRange.literals).pipe(
      Flag.withDescription("The range, against the same span before it"),
      Flag.withDefault("30"),
    ),
  },
  ({ days }) => answer((client) => client.analytics.overview({ query: { days } })),
).pipe(Command.withDescription(descriptionOf(analytics.overview)));

const retention = Command.make(
  "retention",
  {
    variant: Flag.String("variant").pipe(
      Flag.withDescription("Only pairs in one variant: <experiment>=<variant>"),
      Flag.optional,
    ),
    version: Flag.String("version").pipe(
      Flag.withDescription("Only pairs that formed on this build (1.2.0+14), or unknown"),
      Flag.optional,
    ),
  },
  ({ variant, version }) =>
    answer((client) =>
      client.analytics.retention({
        query: { variant: optional(variant), version: optional(version) },
      }),
    ),
).pipe(Command.withDescription(descriptionOf(analytics.retention)));

const journeyRange = Flag.Literals("range", JourneyRange.literals).pipe(
  Flag.withDescription("Days in which step 1 falls (90 without it)"),
  Flag.optional,
);
const breakdown = Flag.String("breakdown").pipe(
  Flag.withDescription("One of the journey's breakdowns: app_version, os, experiment:<key>…"),
  Flag.optional,
);

const journeys = Command.make("journeys", {}, () =>
  answer((client) => client.analytics.journeys()),
).pipe(Command.withDescription(descriptionOf(analytics.journeys)));

const journey = Command.make(
  "journey",
  {
    id: Argument.String("id").pipe(Argument.withDescription("The journey's id (see `journeys`)")),
    range: journeyRange,
    breakdown,
  },
  ({ id, range, breakdown }) =>
    answer((client) =>
      client.analytics.journey({
        params: { id },
        query: { range: optional(range), breakdown: optional(breakdown) },
      }),
    ),
).pipe(Command.withDescription(descriptionOf(analytics.journey)));

const journeyDraft = Command.make(
  "draft-journey",
  {
    json: Flag.String("json").pipe(
      Flag.withDescription('The journey file\'s JSON, such as "$(cat journeys/<id>.json)"'),
    ),
    range: journeyRange,
    breakdown,
  },
  ({ json, range, breakdown }) =>
    answer((client) =>
      client.analytics.draftJourney({
        query: {
          journey: JSON.parse(json),
          range: optional(range),
          breakdown: optional(breakdown),
        },
      }),
    ),
).pipe(Command.withDescription(descriptionOf(analytics.draftJourney)));

const trends = Command.make(
  "trends",
  {
    event: Flag.String("event").pipe(Flag.withDescription("One event name")),
    metric: Flag.Literals("metric", TrendMetric.literals).pipe(Flag.withDefault("count")),
    interval: Flag.Literals("interval", TrendInterval.literals).pipe(Flag.withDefault("day")),
    range: Flag.Literals("range", TrendRange.literals).pipe(Flag.withDefault("30")),
    split: Flag.Literals("split", TrendSplit.literals).pipe(Flag.withDefault("none")),
    key: experimentFlag("key", "The experiment, with --split variant"),
  },
  ({ event, metric, interval, range, split, key }) =>
    answer((client) =>
      client.analytics.trends({
        query: { event, metric, interval, range, split, key: optional(key) },
      }),
    ),
).pipe(Command.withDescription(descriptionOf(analytics.trends)));

const features = Command.make(
  "features",
  { split: experimentFlag("split", "Split by an experiment's variants") },
  ({ split }) =>
    answer((client) => client.analytics.features({ query: { split: optional(split) } })),
).pipe(Command.withDescription(descriptionOf(analytics.features)));

const experimentEndpoints = groups.experiments.endpoints;

const experimentList = Command.make("experiments", {}, () =>
  answer((client) => client.experiments.experiments()),
).pipe(Command.withDescription(descriptionOf(experimentEndpoints.experiments)));

const flagList = Command.make("flags", {}, () =>
  answer((client) => client.experiments.flags()),
).pipe(Command.withDescription(descriptionOf(experimentEndpoints.flags)));

const flagHistory = Command.make(
  "flag-history",
  {
    key: Flag.String("key").pipe(
      Flag.withDescription("One experiment or flag"),
      Flag.withSchema(ExperimentKey),
      Flag.optional,
    ),
    limit: limitFlag(500, 100),
  },
  ({ key, limit }) =>
    answer((client) =>
      client.experiments.flagHistory({ query: { key: optional(key), limit: optional(limit) } }),
    ),
).pipe(Command.withDescription(descriptionOf(experimentEndpoints.flagHistory)));

const pair = Command.make(
  "pair",
  { pairId: Argument.String("pair-id").pipe(Argument.withSchema(PairId)) },
  ({ pairId }) => answer((client) => client.pairs.pair({ params: { pairId } })),
).pipe(Command.withDescription(descriptionOf(groups.pairs.endpoints.pair)));

const operations = groups.operations.endpoints;

const status = Command.make("status", {}, () =>
  answer((client) => client.operations.status()),
).pipe(Command.withDescription(descriptionOf(operations.status)));

const statusHistory = Command.make("status-history", { limit: limitFlag(200, 50) }, ({ limit }) =>
  answer((client) => client.operations.statusHistory({ query: { limit: optional(limit) } })),
).pipe(Command.withDescription(descriptionOf(operations.statusHistory)));

const purchases = Command.make("purchases", { limit: limitFlag(1000, 200) }, ({ limit }) =>
  answer((client) => client.operations.purchases({ query: { limit: optional(limit) } })),
).pipe(Command.withDescription(descriptionOf(operations.purchases)));

const economy = Command.make(
  "economy",
  {
    range: Flag.Int("range").pipe(
      Flag.withDescription("Days back from today, 1 to 90 (30 without it)"),
      Flag.optional,
    ),
    hold: Flag.Int("hold").pipe(
      Flag.withDescription("Hoarding: a balance over this many typical days (14 without it)"),
      Flag.optional,
    ),
  },
  ({ range, hold }) =>
    answer((client) =>
      client.operations.economy({ query: { range: optional(range), hold: optional(hold) } }),
    ),
).pipe(Command.withDescription(descriptionOf(operations.economy)));

const onboarding = Command.make("onboarding", {}, () =>
  answer((client) => client.operations.onboarding()),
).pipe(Command.withDescription(descriptionOf(operations.onboarding)));

const shopEndpoints = groups.shop.endpoints;

const shopItems = Command.make("items", {}, () => answer((client) => client.shop.items())).pipe(
  Command.withDescription(descriptionOf(shopEndpoints.items)),
);

const shopHistory = Command.make("history", { limit: limitFlag(500, 100) }, ({ limit }) =>
  answer((client) => client.shop.history({ query: { limit: optional(limit) } })),
).pipe(Command.withDescription(descriptionOf(shopEndpoints.history)));

/** One subcommand per endpoint of `AdminReadApi`, grouped as the contract groups them. */
export const commandsByGroup = {
  analytics: [overview, retention, journeys, journey, journeyDraft, trends, features],
  experiments: [experimentList, flagList, flagHistory],
  pairs: [pair],
  operations: [status, statusHistory, purchases, economy, onboarding],
  shop: [shopItems, shopHistory],
} as const;

const group = (name: keyof typeof commandsByGroup, description: string) =>
  Command.make(name).pipe(
    Command.withDescription(description),
    Command.withSubcommands(commandsByGroup[name]),
  );

export const billetAdmin = Command.make("billet-admin").pipe(
  Command.withDescription(
    "Reads the admin panel's data as JSON. Read-only. With CF_ACCESS_CLIENT_ID and " +
      "CF_ACCESS_CLIENT_SECRET set (pp run --env-file .env.pass.agents) it uses the agents' " +
      "service token; otherwise it signs you in to the agents' Access application by email " +
      "through cloudflared, opening the browser the first time.",
  ),
  Command.withSubcommands([
    group("analytics", "Overview, retention, journeys, trends, feature usage"),
    group("experiments", "Experiments with results, flags and their history"),
    group("pairs", "One pair by id"),
    group("operations", "Service status, purchases, the economy, onboarding answers"),
    group("shop", "Shop items and their history"),
    report,
  ]),
);
