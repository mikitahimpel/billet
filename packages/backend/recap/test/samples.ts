import { Schema } from "effect";
import { RecapTally } from "@billet/backend-pair-room/recap";

const decodeTally = Schema.decodeUnknownSync(RecapTally);

/** A busy week with nothing clear about it: every rule needs something added to fire. */
export const sampleTally = (over: Record<string, unknown> = {}): RecapTally =>
  decodeTally({
    week: { first: "2026-12-21", last: "2026-12-27" },
    from: 1_766_271_600_000,
    until: 1_766_876_400_000,
    counts: { drawings: 1, photos: 1, words: 1, games: 0, care: 4, pieces: 0, daysTogether: 3 },
    moments: 10,
    evenings: [1, 1, 0, 0, 0, 0, 0],
    games: [],
    notesBefore: [3, 3],
    ...over,
  });
