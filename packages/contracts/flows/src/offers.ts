import { plusProductFor } from "@billet/contracts-domain/plus";
import { Schema } from "effect";

/**
 * What a paywall sells. A flow names an offer and never a price: the prices are the app's Plus
 * prices, so the web and the App Store always ask the same.
 */
export const offers = [
  {
    id: "plus-with-report",
    plans: [plusProductFor("yearly"), plusProductFor("monthly")],
  },
] as const;

export const OfferId = Schema.Literals([offers[0].id]);
export type OfferId = typeof OfferId.Type;

export type Offer = (typeof offers)[number];

export const offerById: Readonly<Record<OfferId, Offer>> = { "plus-with-report": offers[0] };
