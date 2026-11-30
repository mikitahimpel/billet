import { readFileSync } from "node:fs";
import { Schema } from "effect";
import { Flow } from "../src/flow.ts";

export const couplesQuizJson: unknown = JSON.parse(
  readFileSync(new URL("../flows/couples-quiz.json", import.meta.url), "utf8"),
);

export const couplesQuiz: Flow = Schema.decodeUnknownSync(Flow)(couplesQuizJson);
