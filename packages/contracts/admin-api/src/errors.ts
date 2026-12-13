import { Schema } from "effect";

export class NotFound extends Schema.TaggedError<NotFound>()(
  "NotFound",
  {},
  { httpApiStatus: 404 },
) {}

/** Storage could not be read; the cause stays in the Worker's log. */
export class Unavailable extends Schema.TaggedError<Unavailable>()(
  "Unavailable",
  {},
  { httpApiStatus: 503 },
) {}

/** Someone saved since `current` was read. */
export class Conflict extends Schema.TaggedError<Conflict>()(
  "Conflict",
  { current: Schema.Int },
  { httpApiStatus: 409 },
) {}

/** A create under a name that is taken. */
export class Exists extends Schema.TaggedError<Exists>()(
  "Exists",
  { message: Schema.String },
  { httpApiStatus: 409 },
) {}

/** The request decodes but breaks a rule; `message` says which. */
export class Refused extends Schema.TaggedError<Refused>()(
  "Refused",
  { message: Schema.String },
  { httpApiStatus: 400 },
) {}

export class TooLarge extends Schema.TaggedError<TooLarge>()(
  "TooLarge",
  { message: Schema.String },
  { httpApiStatus: 413 },
) {}
