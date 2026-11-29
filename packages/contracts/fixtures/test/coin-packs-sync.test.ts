import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { coinPacks } from "@billet/contracts-domain/coin-packs";
import {
  parcelPriceCeiling,
  plusCollection,
  plusGroup,
  plusProducts,
} from "@billet/contracts-domain/plus";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..", "..");

const readJson = (path: string): unknown => JSON.parse(readFileSync(join(root, path), "utf8"));

// The app bundles its own copy of the packs, and Xcode tests purchases from its StoreKit file.
// Both must sell exactly the canonical packs, at the same coins and prices.
const AppPacks = Schema.Struct({
  packs: Schema.Array(
    Schema.Struct({ id: Schema.String, coins: Schema.Int, price: Schema.String }),
  ),
});

const AppPlus = Schema.Struct({
  plus: Schema.Struct({
    group: Schema.String,
    parcelPriceCeiling: Schema.Int,
    collection: Schema.Array(
      Schema.Struct({ piece: Schema.String, colours: Schema.Array(Schema.String) }),
    ),
    plans: Schema.Array(
      Schema.Struct({
        id: Schema.String,
        plan: Schema.String,
        price: Schema.String,
        trialDays: Schema.Int,
      }),
    ),
  }),
});

const StoreKitConfiguration = Schema.Struct({
  products: Schema.Array(
    Schema.Struct({ productID: Schema.String, displayPrice: Schema.String, type: Schema.String }),
  ),
  subscriptionGroups: Schema.Array(
    Schema.Struct({
      name: Schema.String,
      subscriptions: Schema.Array(
        Schema.Struct({
          productID: Schema.String,
          displayPrice: Schema.String,
          type: Schema.String,
          recurringSubscriptionPeriod: Schema.String,
          familyShareable: Schema.Boolean,
          introductoryOffer: Schema.NullOr(
            Schema.Struct({
              numberOfPeriods: Schema.Int,
              paymentMode: Schema.String,
              subscriptionPeriod: Schema.String,
            }),
          ),
        }),
      ),
    }),
  ),
});

const canonical = coinPacks
  .map(({ id, coins, price }) => ({ id, coins, price }))
  .toSorted((a, b) => a.id.localeCompare(b.id));

describe("the coin packs everywhere", () => {
  it("the app's coin-packs.json sells the canonical packs", () => {
    const { packs } = Schema.decodeUnknownSync(AppPacks)(
      readJson("packages/ios/payments/Sources/Payments/Resources/coin-packs.json"),
    );
    expect(
      packs
        .map(({ id, coins, price }) => ({ id, coins, price }))
        .toSorted((a, b) => a.id.localeCompare(b.id)),
    ).toEqual(canonical);
  });

  it("Ourio.storekit sells the canonical packs as consumables", () => {
    const { products } = Schema.decodeUnknownSync(StoreKitConfiguration)(
      readJson("apps/ios/Ourio.storekit"),
    );
    expect(
      products
        .map(({ productID, displayPrice, type }) => ({ id: productID, price: displayPrice, type }))
        .toSorted((a, b) => a.id.localeCompare(b.id)),
    ).toEqual(canonical.map(({ id, price }) => ({ id, price, type: "Consumable" })));
  });
});

/** App Store Connect offers a trial in whole weeks (1 or 2) or days (3): `P1W`, not `P7D`. */
const trialPeriod = (days: number) => (days % 7 === 0 ? `P${days / 7}W` : `P${days}D`);

describe("Ourio Plus everywhere", () => {
  it("the app's coin-packs.json has the server's Plus collection, in its order", () => {
    const { plus } = Schema.decodeUnknownSync(AppPlus)(
      readJson("packages/ios/payments/Sources/Payments/Resources/coin-packs.json"),
    );
    expect(plus.collection).toEqual(
      plusCollection.map(({ piece, colours }) => ({ piece, colours: [...colours] })),
    );
  });

  it("the app's coin-packs.json sells both plans, monthly first, with the server's ceiling", () => {
    const { plus } = Schema.decodeUnknownSync(AppPlus)(
      readJson("packages/ios/payments/Sources/Payments/Resources/coin-packs.json"),
    );
    expect(plus.group).toBe(plusGroup);
    expect(plus.parcelPriceCeiling).toBe(parcelPriceCeiling);
    expect(
      plus.plans.map(({ id, plan, price, trialDays }) => ({ id, plan, price, trialDays })),
    ).toEqual(
      plusProducts.map(({ id, plan, price, trialDays }) => ({ id, plan, price, trialDays })),
    );
  });

  it("Ourio.storekit has one Plus group with both plans, the year's free week and no Family Sharing", () => {
    const { subscriptionGroups } = Schema.decodeUnknownSync(StoreKitConfiguration)(
      readJson("apps/ios/Ourio.storekit"),
    );
    expect(subscriptionGroups.map(({ name }) => name)).toEqual([plusGroup]);
    const subscriptions = subscriptionGroups.flatMap((group) => group.subscriptions);
    expect(
      subscriptions
        .map(
          ({
            productID,
            displayPrice,
            type,
            recurringSubscriptionPeriod,
            familyShareable,
            introductoryOffer,
          }) => ({
            id: productID,
            price: displayPrice,
            type,
            period: recurringSubscriptionPeriod,
            familyShareable,
            trial:
              introductoryOffer === null
                ? null
                : {
                    numberOfPeriods: introductoryOffer.numberOfPeriods,
                    paymentMode: introductoryOffer.paymentMode,
                    subscriptionPeriod: introductoryOffer.subscriptionPeriod,
                  },
          }),
        )
        .toSorted((a, b) => a.id.localeCompare(b.id)),
    ).toEqual(
      plusProducts
        .map(({ id, price, plan, trialDays }) => ({
          id,
          price,
          type: "RecurringSubscription",
          period: plan === "monthly" ? "P1M" : "P1Y",
          familyShareable: false,
          trial:
            trialDays === 0
              ? null
              : {
                  numberOfPeriods: 1,
                  paymentMode: "free",
                  subscriptionPeriod: trialPeriod(trialDays),
                },
        }))
        .toSorted((a, b) => a.id.localeCompare(b.id)),
    );
  });
});
