import { Option, Schema } from "effect";
import { ClientEvent, ClientEventName } from "@billet/contracts-domain/metrics";

/** The most events one request carries. */
export const maxEventsPerRequest = 20;

/** A bare name (older builds) or a `ClientEvent`; the same when there is no detail. */
export const ReportedEvent = Schema.Union([ClientEventName, ClientEvent]);
export type ReportedEvent = typeof ReportedEvent.Type;

/** See `ClientEvent`. The server answers 204. */
export const ReportEventsRequest = Schema.Struct({
  events: Schema.Array(ReportedEvent).check(Schema.isMaxLength(maxEventsPerRequest)),
});
export type ReportEventsRequest = typeof ReportEventsRequest.Type;

/**
 * What the server reads: the list's shape is checked whole, each event alone. One event a build
 * gets wrong is skipped, and the rest of its batch is still counted, since the app has no way to
 * tell which one was refused and would otherwise lose them all.
 */
export const ReportEventsBody = Schema.Struct({
  events: Schema.Array(Schema.Unknown).check(Schema.isMaxLength(maxEventsPerRequest)),
});
export type ReportEventsBody = typeof ReportEventsBody.Type;

const decodeReported = Schema.decodeUnknownOption(ReportedEvent);

/** The body's events that keep their name's rule, and how many were skipped. */
export const acceptedEventsOf = (
  body: ReportEventsBody,
): { readonly accepted: ReadonlyArray<ClientEvent>; readonly skipped: number } => {
  const accepted = body.events.flatMap((raw) =>
    Option.match(decodeReported(raw), {
      onNone: () => [],
      onSome: (event) => [clientEventOf(event)],
    }),
  );
  return { accepted, skipped: body.events.length - accepted.length };
};

/** Either form as a `ClientEvent`. */
export const clientEventOf = (event: ReportedEvent): ClientEvent =>
  typeof event === "string" ? { name: event } : event;
