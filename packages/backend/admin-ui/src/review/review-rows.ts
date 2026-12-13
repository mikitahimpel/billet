import { cell, mono, momentCell, numberCell, pill, type RecordRow, text } from "../ui/records.ts";
import type { ReviewChange, ReviewCodeView } from "@billet/contracts-admin-api/review";

/** The longest a code may live; the Worker refuses more (`reviewCodeMaxDays`). App Review rarely
 * takes over a week. */
export const MAX_CODE_DAYS = 30;
export const DEFAULT_CODE_DAYS = "7";

export type DaysCheck =
  | { readonly _tag: "Valid"; readonly days: number }
  | { readonly _tag: "Invalid"; readonly problem: string };

/** The days box as the Worker will take it: a whole number from 1 to 30. */
export const checkDays = (input: string): DaysCheck => {
  const trimmed = input.trim();
  const days = Number(trimmed);
  const whole = trimmed !== "" && Number.isInteger(days);
  if (!whole || days < 1 || days > MAX_CODE_DAYS) {
    return { _tag: "Invalid", problem: `A whole number of days from 1 to ${MAX_CODE_DAYS}.` };
  }
  return { _tag: "Valid", days };
};

export const liveCode = (codes: ReadonlyArray<ReviewCodeView>): ReviewCodeView | undefined =>
  codes.find((code) => code.live);

export const codeRow = (code: ReviewCodeView): RecordRow => ({
  key: `${code.lastFour}-${code.createdAt}`,
  search: `${code.lastFour} ${code.createdBy}`,
  tags: [],
  cells: [
    cell(code.lastFour, mono(`…${code.lastFour}`), code.live ? pill("live", "good") : pill("off")),
    momentCell(code.createdAt, "exact"),
    cell(code.createdBy, text(code.createdBy)),
    momentCell(code.expiresAt, "exact"),
    numberCell(code.claims),
    momentCell(code.lastClaimedAt, "relative"),
  ],
});

const ACTION_TONES = { issue: "info", revoke: "neutral", wipe: "bad" } as const;

export const changeRow = (change: ReviewChange): RecordRow => ({
  key: String(change.id),
  search: `${change.action} ${change.by}`,
  tags: [],
  cells: [
    momentCell(change.at, "exact"),
    cell(change.action, pill(change.action, ACTION_TONES[change.action])),
    change.lastFour === null ? cell(null) : cell(change.lastFour, mono(`…${change.lastFour}`)),
    cell(change.by, text(change.by)),
  ],
});
