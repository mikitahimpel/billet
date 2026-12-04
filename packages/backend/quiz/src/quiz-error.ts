import { Data } from "effect";

/** An unknown pack, or the quiz is closed to the caller: both read as a route that doesn't exist. */
export class QuizNotFound extends Data.TaggedError("QuizNotFound") {}

/** Answers that don't fit the pack: an unknown question, option or point. */
export class QuizAnswersInvalid extends Data.TaggedError("QuizAnswersInvalid") {}

/** Both partners answered, so the answers are locked; or the app answered an older version. */
export class QuizLocked extends Data.TaggedError("QuizLocked")<{
  readonly reason: "locked" | "version";
}> {}

/** A pack after the first needs Plus to answer. */
export class QuizNeedsPlus extends Data.TaggedError("QuizNeedsPlus") {}

/** Storage, pairing, flags or Plus could not answer. `reason` is a fixed label. */
export class QuizUnavailable extends Data.TaggedError("QuizUnavailable")<{
  readonly reason: string;
  readonly cause?: unknown;
}> {}
