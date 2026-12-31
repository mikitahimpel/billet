import { Schema } from "effect";
import en from "../i18n/en.json" with { type: "json" };
import ru from "../i18n/ru.json" with { type: "json" };
import firstGame from "../journeys/first-game.json" with { type: "json" };
import invitePartner from "../journeys/invite-partner.json" with { type: "json" };
import pairFirstWeek from "../journeys/pair-first-week.json" with { type: "json" };
import { Journey } from "./journey.ts";
import type { Catalog } from "./validate-journey.ts";

// Every file in `journeys/` is imported here once; the catalog test fails on a file left out.
// The bundler of the Worker and of the admin has no glob, so the list is written out.

export const journeyTexts: Catalog = { en, ru };

/** In the order the admin lists them. A file that does not decode fails at start-up and in CI. */
export const journeys: ReadonlyArray<Journey> = [firstGame, invitePartner, pairFirstWeek].map(
  (json) => Schema.decodeUnknownSync(Journey)(json),
);

export const journeyById = (id: string): Journey | undefined =>
  journeys.find((journey) => journey.id === id);
