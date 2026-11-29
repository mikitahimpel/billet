import { Schema } from "effect";
import { Answers } from "../src/answers.ts";

const answers = Schema.decodeUnknownSync(Answers);

/** Two people's answers to the couples quiz, chosen so the counts are known: 7 of 10 match. */
export const alex = answers({
  evening: { _tag: "Single", option: "cook" },
  "quiet-night": { _tag: "Scale", value: 4 },
  saturday: { _tag: "Multi", options: ["walk", "market"] },
  "weekend-pace": { _tag: "Scale", value: 2 },
  dinner: { _tag: "Single", option: "together" },
  tidy: { _tag: "Scale", value: 3 },
  "trip-kind": { _tag: "Single", option: "city" },
  "plan-ahead": { _tag: "Scale", value: 3 },
  "small-things": { _tag: "Multi", options: ["coffee"] },
  awake: { _tag: "Single", option: "morning" },
});

export const sam = answers({
  evening: { _tag: "Single", option: "cook" }, // match
  "quiet-night": { _tag: "Scale", value: 5 }, // match, one point apart
  saturday: { _tag: "Multi", options: ["market", "trip"] }, // match, shares market
  "weekend-pace": { _tag: "Scale", value: 5 }, // differs
  dinner: { _tag: "Single", option: "take-turns" }, // differs
  tidy: { _tag: "Scale", value: 3 }, // match
  "trip-kind": { _tag: "Single", option: "city" }, // match
  "plan-ahead": { _tag: "Scale", value: 2 }, // match
  "small-things": { _tag: "Multi", options: ["note", "song"] }, // differs
  awake: { _tag: "Single", option: "morning" }, // match
});

/** Sam with two questions left out, as on a branch that skips them. */
export const samSkipped = answers(
  Object.fromEntries(
    Object.entries(Schema.encodeSync(Answers)(sam)).filter(
      ([step]) => step !== "tidy" && step !== "awake",
    ),
  ),
);
