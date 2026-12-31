import { Schema } from "effect";

const hourMillis = 3_600_000;
const dayMillis = 24 * hourMillis;

/** Hours or days, written as a journey file reads best: `2h`, `48h`, `14d`. */
export const Duration = Schema.String.check(Schema.isPattern(/^[1-9][0-9]{0,3}[hd]$/)).pipe(
  Schema.brand("JourneyDuration"),
);
export type Duration = typeof Duration.Type;

export const millisOf = (duration: Duration): number => {
  const amount = Number(duration.slice(0, -1));
  return duration.endsWith("d") ? amount * dayMillis : amount * hourMillis;
};

/** Basin keeps every event, but a funnel over more than a quarter answers nothing a shorter
 * one doesn't, and its query grows with the window. */
export const maxWindowMillis = 90 * dayMillis;
