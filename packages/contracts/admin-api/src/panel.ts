import { Schema } from "effect";
import { FlagConfig } from "@billet/contracts-domain/flag-config";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { AppStatus } from "@billet/contracts-http-api/status";
import { FunnelDefinition } from "./funnel.ts";
import { Limit } from "./share.ts";

export const Me = Schema.Struct({
  email: Schema.String,
  /** The Alchemy stage, so no change hits the wrong one. */
  environment: Schema.String,
}).annotate({ identifier: "Me" });

export const AppEvent = Schema.Struct({
  name: Schema.String,
  label: Schema.String,
  source: Schema.Literals(["app", "server"]),
  total: Schema.Number,
  previousTotal: Schema.Number,
  /** One count per day of the range, oldest first. */
  daily: Schema.Array(Schema.Number),
  pairs7d: Schema.Number,
  people: Schema.Number,
  firstDay: Schema.NullOr(Schema.String),
  lastDay: Schema.NullOr(Schema.String),
});

const HintArm = Schema.Struct({
  shown: Schema.Number,
  dismissed: Schema.Number,
  acted: Schema.Number,
  actedRate: Schema.NullOr(Schema.Number),
});

export const AppEvents = Schema.Struct({
  today: Schema.String,
  range: Schema.Struct({
    days: Schema.Literals([7, 30, 90]),
    from: Schema.String,
    to: Schema.String,
  }),
  days: Schema.Array(Schema.String),
  events: Schema.Array(AppEvent),
  top: Schema.Array(
    Schema.Struct({
      name: Schema.String,
      items: Schema.Array(
        Schema.Struct({
          detail: Schema.String,
          count: Schema.Number,
          /** A price in coins, for names that carry one. */
          total: Schema.optional(Schema.Number),
        }),
      ),
    }),
  ),
  hints: Schema.Array(
    Schema.Struct({
      hint: Schema.String,
      show: HintArm,
      hold: HintArm,
      lift: Schema.NullOr(Schema.Number),
    }),
  ),
}).annotate({ identifier: "AppEvents" });

export const ReportsQuery = { limit: Schema.optional(Limit(1000)) };

/** `details` is what the reporter typed: the one place the panel shows a person's words. */
export const Reports = Schema.Struct({
  reports: Schema.Array(
    Schema.Struct({
      id: Schema.String,
      reporterId: Schema.String,
      reportedId: Schema.String,
      pairId: Schema.String,
      reason: Schema.String,
      details: Schema.NullOr(Schema.String),
      noteId: Schema.NullOr(Schema.String),
      createdAt: Schema.Number,
    }),
  ),
  total: Schema.Number,
}).annotate({ identifier: "Reports" });

export const FlagParams = { key: ExperimentKey };

export const SaveFlag = Schema.Struct({ config: FlagConfig, expectedVersion: Schema.Int });

export const ExperimentActionParams = {
  key: ExperimentKey,
  action: Schema.Literals(["start", "stop", "kill", "unkill"]),
};

export const ExpectedVersion = Schema.Struct({ expectedVersion: Schema.Int });

export const OverrideParams = { pairId: PairId, key: ExperimentKey };

export const SetOverride = Schema.Struct({ variant: VariantId });

export const SaveFunnel = Schema.Struct({
  name: Schema.String.check(Schema.isTrimmed(), Schema.isMinLength(1), Schema.isMaxLength(80)),
  definition: FunnelDefinition,
});

export const FunnelParams = {
  id: Schema.String.check(Schema.isPattern(/^[0-9a-f-]{36}$/)),
};

export const SaveStatus = Schema.Struct({ status: AppStatus, expectedVersion: Schema.Int });

export const CreateShopItem = Schema.Struct({ item: ShopCatalogItem, active: Schema.Boolean });

export const SaveShopItem = Schema.Struct({
  item: ShopCatalogItem,
  active: Schema.Boolean,
  expectedVersion: Schema.Int,
});

export const ShopItemParams = { id: Schema.String };

export const ShopOrder = Schema.Struct({
  ids: Schema.Array(Schema.String).check(Schema.isMaxLength(500)),
});

/** A picture is stored under a hash of its bytes. */
export const ShopArtKey = Schema.Struct({ key: Schema.String });
