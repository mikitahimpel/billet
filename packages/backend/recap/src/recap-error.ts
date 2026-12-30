import { Data } from "effect";

/** The recap is closed to the caller, or there is no room yet: read as a route that doesn't exist. */
export class RecapNotFound extends Data.TaggedError("RecapNotFound") {}

/** Pairing, flags, Plus, the room or the quiz could not answer. `reason` is a fixed label. */
export class RecapUnavailable extends Data.TaggedError("RecapUnavailable")<{
  readonly reason: string;
  readonly cause?: unknown;
}> {}
