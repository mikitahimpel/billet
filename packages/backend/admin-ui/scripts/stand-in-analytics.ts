// The analytics answers of the stand-in API (scripts/stand-in.mjs): the Worker's own builders run
// over `makeSeed`'s made-up pairs, so the pages see the shapes, the "too few" gaps and the
// validation the real routes give. Journeys come from the catalog, counted over rows made from
// the seed (`journeyRowsOf`).
import { buildAppEvents } from "@billet/backend-admin/admin-app-events";
import { buildFeatureUsage } from "@billet/backend-admin/admin-features";
import { buildJourneyReport, breakdownByName } from "@billet/backend-admin/journey-funnel";
import type { JourneyEventRow } from "@billet/backend-admin/journey-sql";
import { buildOverview } from "@billet/backend-admin/admin-overview";
import { buildRetentionGrid } from "@billet/backend-admin/admin-retention";
import { buildTrends } from "@billet/backend-admin/admin-trends";
import {
  JourneyEventName as EventName,
  Journey,
  journeyEventNames,
} from "@billet/contracts-journeys/journey";
import { journeyById, journeys, journeyTexts } from "@billet/contracts-journeys/journey-catalog";
import { validateJourney } from "@billet/contracts-journeys/validate-journey";
import { makeSeed } from "@billet/backend-admin/seed-data";
import { Schema } from "effect";
import { JourneyRange } from "@billet/contracts-admin-api/journeys";
import {
  TrendInterval,
  TrendMetric,
  TrendRange,
  TrendSplit,
} from "@billet/contracts-admin-api/trends";

export interface Answer {
  readonly status: number;
  readonly body?: unknown;
}

const ok = (body: unknown): Answer => ({ status: 200, body });
const invalid: Answer = {
  status: 400,
  body: { _tag: "Refused", message: "The request is not in the expected shape." },
};

/** The same alphabet the Worker checks an experiment key and a build against. */
const EXPERIMENT_KEY = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const VARIANT_FILTER = /^[a-z0-9]+(?:-[a-z0-9]+)*=[a-z0-9]+(?:-[a-z0-9]+)*$/;
const BUILD = /^(?:unknown|\d{1,4}(?:\.\d{1,4}){0,3}(?:\+\d{1,8})?)$/;
const DAYS = ["7", "30", "90"];
const minute = 60_000;

const decodes =
  <S extends Schema.Top>(schema: S) =>
  (value: unknown): value is S["Type"] =>
    Schema.is(schema)(value);

const optionalMatch = (value: string | null, pattern: RegExp) =>
  value === null || pattern.test(value);

/**
 * The seed has per-day rows and no onboarding, invite shares or games, so the stand-in adds them,
 * made up like the rest: each person saw and finished onboarding ten minutes before their first
 * row and shared an invite when they made one, and every other pair started a game an hour after
 * its first note.
 */
const journeyRowsOf = (
  events: ReadonlyArray<{
    readonly pairId: string;
    readonly userId: string;
    readonly name: string;
    readonly firstAt: number;
    readonly appVersion?: string | null;
    readonly os?: string | null;
  }>,
): ReadonlyArray<JourneyEventRow> => {
  const rowOf = (event: (typeof events)[number], name: string, at: number, detail = "") => ({
    at,
    name,
    detail,
    userId: event.userId,
    pairId: event.pairId,
    appVersion: event.appVersion ?? "",
    os: event.os ?? "",
    platform: "ios" as const,
    capped: false,
  });
  const rows: Array<JourneyEventRow> = events.map((event) =>
    rowOf(event, event.name, event.firstAt),
  );
  const firstOfPerson = new Map<string, (typeof events)[number]>();
  const firstNoteOfPair = new Map<string, (typeof events)[number]>();
  for (const event of events) {
    const first = firstOfPerson.get(event.userId);
    if (first === undefined || event.firstAt < first.firstAt)
      firstOfPerson.set(event.userId, event);
    if (event.name === "InviteCreated")
      rows.push(rowOf(event, "InviteShared", event.firstAt, "messages"));
    if (event.name === "NoteSent" && event.pairId !== "") {
      const note = firstNoteOfPair.get(event.pairId);
      if (note === undefined || event.firstAt < note.firstAt)
        firstNoteOfPair.set(event.pairId, event);
    }
  }
  for (const first of firstOfPerson.values()) {
    const at = first.firstAt - 10 * minute;
    rows.push({ ...rowOf(first, "OnboardingStepViewed", at, "age"), pairId: "" });
    rows.push({ ...rowOf(first, "OnboardingStepAnswered", at + minute, "goals"), pairId: "" });
  }
  [...firstNoteOfPair.values()].forEach((note, index) => {
    if (index % 2 === 0)
      rows.push(rowOf(note, "GameStarted", note.firstAt + 60 * minute, "sudoku"));
  });
  return rows;
};

export const makeAnalytics = (options: { readonly empty: boolean }) => {
  const today = new Date().toISOString().slice(0, 10);
  const seed = options.empty
    ? { users: [], flags: [], events: [], details: [] }
    : makeSeed({ today });
  const { events, flags, details } = seed;
  const journeyRows = journeyRowsOf(events);

  const overview = (search: URLSearchParams) => {
    const days = search.get("days");
    if (days !== null && !DAYS.includes(days)) return invalid;
    return ok(buildOverview(events, flags, seed.users.length, today, Number(days ?? 30)));
  };

  const appEvents = (search: URLSearchParams) => {
    const days = search.get("days");
    if (days !== null && !DAYS.includes(days)) return invalid;
    return ok(buildAppEvents(events, today, Number(days ?? 30), details));
  };

  const retention = (search: URLSearchParams) => {
    const variant = search.get("variant");
    const version = search.get("version");
    if (!optionalMatch(variant, VARIANT_FILTER) || !optionalMatch(version, BUILD)) return invalid;
    const [key = "", chosen = ""] = variant?.split("=") ?? [];
    return ok(
      buildRetentionGrid(events, flags, today, {
        variant: variant === null ? undefined : { key, variant: chosen },
        appVersion: version ?? undefined,
      }),
    );
  };

  const report = (journey: Journey, search: URLSearchParams): Answer => {
    const range = search.get("range") ?? undefined;
    const name = search.get("breakdown");
    if (range !== undefined && !decodes(JourneyRange)(range)) return invalid;
    const breakdown = name === null ? undefined : breakdownByName(journey, name);
    if (name !== null && breakdown === undefined) return invalid;
    return ok(
      buildJourneyReport(journeyRows, flags, today, journey, { range, breakdown, now: Date.now() }),
    );
  };

  const draft = (search: URLSearchParams): Answer => {
    let json: unknown;
    try {
      json = JSON.parse(search.get("journey") ?? "");
    } catch {
      return invalid;
    }
    if (!decodes(Journey)(json)) return invalid;
    const problem = validateJourney(json, journeyTexts)[0];
    if (problem !== undefined)
      return { status: 400, body: { _tag: "Refused", message: problem.message } };
    return report(json, search);
  };

  const TrendsQuery = Schema.Struct({
    event: EventName,
    metric: TrendMetric,
    interval: TrendInterval,
    range: TrendRange,
    split: TrendSplit,
  });

  const trends = (search: URLSearchParams) => {
    const query = {
      event: search.get("event"),
      metric: search.get("metric"),
      interval: search.get("interval"),
      range: search.get("range"),
      split: search.get("split"),
    };
    const key = search.get("key");
    if (!decodes(TrendsQuery)(query) || !optionalMatch(key, EXPERIMENT_KEY)) return invalid;
    return ok(buildTrends(events, flags, today, { ...query, key: key ?? undefined }));
  };

  const features = (search: URLSearchParams) => {
    const split = search.get("split");
    if (!optionalMatch(split, EXPERIMENT_KEY)) return invalid;
    return ok(buildFeatureUsage(events, flags, today, { split: split ?? undefined }));
  };

  /** The answer to an analytics route, or null for a path this module doesn't serve. */
  return (method: string, url: URL): Answer | null => {
    const route = `${method} ${url.pathname}`;
    switch (route) {
      case "GET /admin/api/overview":
        return overview(url.searchParams);
      case "GET /admin/api/app-events":
        return appEvents(url.searchParams);
      case "GET /admin/api/retention":
        return retention(url.searchParams);
      case "GET /admin/api/journeys":
        return ok({ journeys, events: journeyEventNames });
      case "GET /admin/api/journey-draft":
        return draft(url.searchParams);
      case "GET /admin/api/trends":
        return trends(url.searchParams);
      case "GET /admin/api/features":
        return features(url.searchParams);
    }
    const one = url.pathname.match(/^\/admin\/api\/journeys\/([^/]+)$/);
    const journey = one === null ? undefined : journeyById(one[1] ?? "");
    if (method === "GET" && one !== null) {
      return journey === undefined
        ? { status: 404, body: { _tag: "NotFound" } }
        : report(journey, url.searchParams);
    }
    return null;
  };
};
