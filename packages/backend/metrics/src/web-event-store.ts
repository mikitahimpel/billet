import { Context, Effect, Layer } from "effect";
import type { WebEvent } from "@billet/contracts-web-events/web-event";

/**
 * One row of the Basin table `web_events`, named as its columns (docs/web-analytics.md). No IP
 * address, browser name, cookie or id: a row says only which page, from where, on what kind of
 * device, so two rows can never be joined into one visitor.
 */
export interface WebEventRecord {
  readonly id: string;
  /** Epoch milliseconds, when the server took the event. */
  readonly ts: number;
  /** UTC calendar day, `YYYY-MM-DD`. */
  readonly day: string;
  readonly name: WebEvent["name"];
  readonly path: string;
  readonly place: string | null;
  readonly referrer: string | null;
  readonly utm_source: string | null;
  readonly utm_medium: string | null;
  readonly utm_campaign: string | null;
  readonly campaign: string | null;
  /** Empty for now: kept for an invite link's visit. */
  readonly invite: string | null;
  readonly country: string | null;
  readonly device: WebEvent["device"];
}

/** Basin's `web_events`. `append` never fails: a lost batch is logged with a fixed label. */
export class WebEventStore extends Context.Service<
  WebEventStore,
  { readonly append: (records: ReadonlyArray<WebEventRecord>) => Effect.Effect<void> }
>()("@billet/backend-metrics/WebEventStore") {
  /** Writes nothing. For tests and for a Worker without the stream bound. */
  static readonly silent = Layer.succeed(WebEventStore, { append: () => Effect.void });
}

export const webEventRecordOf = (event: WebEvent, id: string, at: number): WebEventRecord => ({
  id,
  ts: at,
  day: new Date(at).toISOString().slice(0, 10),
  name: event.name,
  path: event.path,
  place: event.place ?? null,
  referrer: event.referrer ?? null,
  utm_source: event.utmSource ?? null,
  utm_medium: event.utmMedium ?? null,
  utm_campaign: event.utmCampaign ?? null,
  campaign: event.campaign ?? null,
  invite: null,
  country: event.country ?? null,
  device: event.device,
});
