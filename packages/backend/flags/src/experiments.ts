import { Context, Layer, Schema } from "effect";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";

/** `draft`: only pairs with an override; `running`: pairs enter as they read their flags and
 * keep their variant; `stopped`: nobody new enters, pairs already in keep theirs. */
export const ExperimentStatus = Schema.Literals(["draft", "running", "stopped"]);
export type ExperimentStatus = typeof ExperimentStatus.Type;

/** `experiment` compares variants on one primary metric; `flag` is a Labs setting rolled out
 * remotely, with no comparison. */
export const ExperimentKind = Schema.Literals(["experiment", "flag"]);
export type ExperimentKind = typeof ExperimentKind.Type;

/** Pairing allows 13–17 with 13–17 and 18+ with 18+. */
export const AgeBand = Schema.Literals(["13-17", "18+"]);
export type AgeBand = typeof AgeBand.Type;

/** `<marketing>` or `<marketing>+<build>`, as the app sends it: `1.2`, `1.2.0+14`. */
export const AppVersionBound = Schema.String.check(
  Schema.isPattern(/^\d{1,4}(\.\d{1,4}){0,3}(\+\d{1,8})?$/),
);

/** A UTC moment to the minute or finer, as the admin writes it: `2026-11-05T09:30Z`. */
export const PairedSince = Schema.String.check(
  Schema.isPattern(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?Z$/),
  Schema.makeFilter((value) => !Number.isNaN(Date.parse(value)) || "not a real moment"),
);

/** Every rule given must hold. A pair the rules leave out is not listed at all, so its app keeps
 * its built-in default. */
export const Targeting = Schema.Struct({
  /** Inclusive. A build that sent no version is left out by either bound. */
  minAppVersion: Schema.optional(AppVersionBound),
  maxAppVersion: Schema.optional(AppVersionBound),
  /** Pairs whose band is known and listed. Empty or absent: every pair, known band or not. */
  ageBands: Schema.optional(Schema.Array(AgeBand)),
  /** Set to the experiment's start to keep it to new pairs. A pair whose formation time is
   * unknown is left out. */
  pairedSince: Schema.optional(PairedSince),
  /** Only these pairs, for a test on the owner's own pair. Empty or absent: every pair. */
  pairIds: Schema.optional(Schema.Array(PairId).check(Schema.isMaxLength(200))),
});
export type Targeting = typeof Targeting.Type;

/** The unit is the pair, so both partners see the same variant. Every variant must already be in
 * a reviewed build: assignment never turns on code App Review has not seen. */
export interface Experiment {
  readonly key: ExperimentKey;
  readonly kind: ExperimentKind;
  /** One or two plain sentences: what it changes, and for an experiment its primary metric. */
  readonly description: string;
  /** Variants in a fixed order, with a whole-number weight each. The default is one of them. */
  readonly variants: ReadonlyArray<{ readonly id: VariantId; readonly weight: number }>;
  /** What a pair gets when it is inside the targeting but outside the exposure. */
  readonly default: VariantId;
  /** Whole percent of targeted pairs that enter. The rest get the default and are not analysed. */
  readonly exposure: number;
  readonly status: ExperimentStatus;
  /** On: the server stops delivering it to anyone, overrides included; every app falls back. */
  readonly killed: boolean;
  readonly targeting: Targeting;
}

export interface ExperimentSpec {
  readonly key: string;
  readonly kind?: ExperimentKind;
  readonly description?: string;
  /** Variant id to weight. At least two. The order here is the order assignment walks. */
  readonly variants: Readonly<Record<string, number>>;
  readonly default: string;
  readonly exposure: number;
  /** `running` when left out. */
  readonly status?: ExperimentStatus;
  readonly killed: boolean;
  readonly targeting?: Targeting;
}

const decodeKey = Schema.decodeSync(ExperimentKey);
const decodeVariant = Schema.decodeSync(VariantId);
const decodeTargeting = Schema.decodeUnknownSync(Targeting);

/** Checks a spec and fills in the types. Throws on a mistake, so a bad registry fails at start-up. */
export const defineExperiment = (spec: ExperimentSpec): Experiment => {
  const entries = Object.entries(spec.variants);
  if (entries.length < 2) throw new Error(`${spec.key}: an experiment needs at least two variants`);
  for (const [id, weight] of entries) {
    if (!Number.isInteger(weight) || weight < 0) {
      throw new Error(`${spec.key}: the weight of ${id} must be a whole number of 0 or more`);
    }
  }
  if (entries.every(([, weight]) => weight === 0)) {
    throw new Error(`${spec.key}: at least one variant needs a weight above 0`);
  }
  if (!(spec.default in spec.variants)) {
    throw new Error(`${spec.key}: the default ${spec.default} is not one of its variants`);
  }
  if (!Number.isInteger(spec.exposure) || spec.exposure < 0 || spec.exposure > 100) {
    throw new Error(`${spec.key}: exposure is a whole percent from 0 to 100`);
  }
  if ((spec.description ?? "").length > 500) {
    throw new Error(`${spec.key}: the description is over 500 characters`);
  }
  return {
    key: decodeKey(spec.key),
    kind: spec.kind ?? "experiment",
    description: spec.description ?? "",
    variants: entries.map(([id, weight]) => ({ id: decodeVariant(id), weight })),
    default: decodeVariant(spec.default),
    exposure: spec.exposure,
    status: spec.status ?? "running",
    killed: spec.killed,
    targeting: decodeTargeting(spec.targeting ?? {}),
  };
};

export const defineExperiments = (
  specs: ReadonlyArray<ExperimentSpec>,
): ReadonlyArray<Experiment> => {
  const experiments = specs.map(defineExperiment);
  const keys = new Set(experiments.map(({ key }) => key));
  if (keys.size !== experiments.length) throw new Error("two experiments share a key");
  return experiments;
};

/** Key, kind and variant ids must match the app (WidgetBridge/RemoteFlags.swift, checked by a
 * Swift test reading this file); the admin panel overrides the rest in D1. Entries stay after
 * they end so a key is never reused; variant ids are the app's case names in kebab-case. */
export const registry: ReadonlyArray<Experiment> = defineExperiments([
  // A Labs choice on the phone still wins over these.
  {
    key: "room-lighting",
    kind: "flag",
    description: "How the rooms are lit (Labs > Lighting).",
    variants: {
      "amber-lantern": 1,
      off: 0,
      "fairy-lights": 0,
      "golden-hour": 0,
      "neon-night": 0,
      candle: 0,
    },
    default: "amber-lantern",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "window-view",
    kind: "flag",
    description: "What the room's window looks out on (Labs > Window view).",
    variants: {
      "suburb-night": 1,
      "rainy-suburb": 0,
      "snowy-december": 0,
      "summer-cul-de-sac": 0,
      "dorm-quad": 0,
      "fire-escape": 0,
      "pink-dusk": 0,
      "sunset-beach": 0,
      "forest-cabin": 0,
      "moonlit-peaks": 0,
      "neon-street": 0,
      "rooftops-dusk": 0,
      "autumn-park": 0,
      "misty-lake": 0,
      "desert-stars": 0,
    },
    default: "suburb-night",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // Off: the purchase routes answer 404 and the app offers no coin packs (docs/payments.md).
  {
    key: "payments",
    kind: "flag",
    description:
      "Whether coins can be bought for money (the purchase routes and the shop's packs).",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // Off: every `/v1/plus*` route answers 404 and the app shows no Plus row or card
  // (docs/subscription.md). Accounts that said they are 13 to 17 never get Plus, flag or not.
  {
    key: "plus",
    kind: "flag",
    description: "Whether Ourio Plus, the pair's monthly parcel, is offered and sold.",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // Off: every `/v1/flows/*` route answers 404, so no web flow, run, checkout or claim is
  // reachable (docs/web-flows.md). Counts only when on for everyone: a visitor has no pair.
  {
    key: "web-flows",
    kind: "flag",
    description:
      "Whether the web flows (the quiz on the site, its paywall and the claim code) are served.",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // Off: the app offers no claim code and the claim routes answer 404, whatever `web-flows` says
  // (docs/web-flows.md). Counts only when on for everyone: a buyer who just installed has no pair.
  {
    key: "web-claim",
    kind: "flag",
    description: "Whether the app offers to take a claim code from the quiz's checkout.",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // Off: every `/v1/quiz*` route answers 404 and the app shows no quiz (docs/plus-pair.md). The
  // dev stage ignores it. For a caller with no pair it counts only when on for everyone.
  {
    key: "pair-report",
    kind: "flag",
    description: "Whether the couple quiz, side by side and the Plus reading are in the Us tab.",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "cat-school",
    kind: "flag",
    description:
      "Whether the pair can teach the cat tricks, ask for them and send each other routines (docs/cat-school.md).",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "mischief",
    kind: "flag",
    description:
      "Whether the pair can play Mischief: hide the toy mouse at a spot in the room for the partner to find, with the cat's hints (docs/mischief.md).",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "pick-tonight",
    kind: "flag",
    description: "Whether To watch offers Pick tonight, the swipe deck that finds a film for both.",
    variants: { on: 1, off: 0 },
    default: "on",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // On: the pair's titles come from Wikidata, not TMDB, in the same shapes (docs/titles-source.md).
  // The dev stage ignores it. For a caller with no pair it counts only when on for everyone.
  {
    key: "titles-free",
    kind: "flag",
    description:
      "Whether To watch and Pick tonight get their titles from Wikidata (free, no posters or where to watch) instead of TMDB.",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  // Rollback for everyone: `live` as the only weighted variant, or kill it (docs/baked-shell.md).
  {
    key: "room-shell",
    kind: "flag",
    description:
      "How the rooms' walls, floor and furniture are made: live boxes or a baked model (Labs > Room shell).",
    variants: { live: 1, baked: 0 },
    default: "live",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "rooms",
    kind: "experiment",
    description:
      "Which rooms a new pair gets in Ourio: both (Room and City), only the Room, or only the City. " +
      "Primary metric: both partners active on day 7. Set Paired since to the start, so only new pairs enter.",
    variants: { both: 1, "room-only": 1, "city-only": 1 },
    default: "both",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "hints",
    kind: "experiment",
    description:
      "Whether a pair sees the hints after the onboarding: show, or hold (the holdout sees none and reports the hints it would have had). " +
      "Primary metric: per hint, the shown to acted rate against the holdout (admin, In the app).",
    variants: { show: 9, hold: 1 },
    default: "show",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "story",
    kind: "experiment",
    description:
      'Whether a pair gets the Secret life of the cat: off, or on (the episode "The fish plush is gone", told in five beats with a different half of each clue for each partner, pinned on the corkboard). ' +
      "Primary metric: both partners active on day 14; inside on, the pairs that reach the ending. Set Paired since to the start, so only new pairs enter.",
    variants: { off: 1, on: 1 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "pair-puzzles",
    kind: "experiment",
    description:
      "Whether a pair gets the two co-op puzzles on the Us tab's Games shelf: off, or on (Sudoku for two and A way up, played together live). " +
      "Primary metric: the share of sessions of three minutes or more; inside on, the rounds finished.",
    variants: { off: 1, on: 1 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "two-keys",
    kind: "flag",
    description:
      "Whether a pair gets Two keys on the Us tab's Games shelf: off, or on (one lock, each partner holding half of its clues; docs/games-next.md).",
    variants: { off: 1, on: 0 },
    default: "off",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "home-layout",
    kind: "flag",
    description: "How Home is laid out around the room (Labs > Home).",
    variants: {
      classic: 1,
      immersive: 0,
      "living-window": 0,
      "night-and-day": 0,
    },
    default: "classic",
    exposure: 100,
    status: "draft",
    killed: false,
  },
]);

/** The catalogue a `FlagsService` works from: the registry, or what a test supplies. */
export class Experiments extends Context.Service<Experiments, ReadonlyArray<Experiment>>()(
  "@billet/backend-flags/Experiments",
) {
  static readonly live = Layer.succeed(Experiments, registry);
  static readonly with = (experiments: ReadonlyArray<Experiment>) =>
    Layer.succeed(Experiments, experiments);
}
