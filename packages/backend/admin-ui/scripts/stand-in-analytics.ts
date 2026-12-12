// The analytics answers of the stand-in API (scripts/stand-in.mjs): the Worker's own builders run
// over `makeSeed`'s made-up pairs, so the pages see the shapes, the "too few" gaps and the
// validation the real routes give. Saved funnels live in memory until the stand-in stops.
import { buildAppEvents } from "@billet/backend-admin/admin-app-events";
import { buildFeatureUsage } from "@billet/backend-admin/admin-features";
import { buildFunnel } from "@billet/backend-admin/admin-funnel";
import { buildOverview } from "@billet/backend-admin/admin-overview";
import { buildRetentionGrid } from "@billet/backend-admin/admin-retention";
import { buildTrends } from "@billet/backend-admin/admin-trends";
import { EventName } from "@billet/contracts-admin-api/funnel";
import { makeSeed } from "@billet/backend-admin/seed-data";
import { Schema } from "effect";
import {
  FunnelDefinition,
  funnelEventNames,
  FunnelRange,
} from "@billet/contracts-admin-api/funnel";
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
  body: { error: "invalid", message: "The request is not in the expected shape." },
};

/** The same alphabet the Worker checks an experiment key and a build against. */
const EXPERIMENT_KEY = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const VARIANT_FILTER = /^[a-z0-9]+(?:-[a-z0-9]+)*=[a-z0-9]+(?:-[a-z0-9]+)*$/;
const BUILD = /^(?:unknown|\d{1,4}(?:\.\d{1,4}){0,3}(?:\+\d{1,8})?)$/;
const DAYS = ["7", "30", "90"];
const FUNNEL_ID = /^[0-9a-f-]{36}$/;
const NAME_LIMIT = 80;

const decodes =
  <S extends Schema.Top>(schema: S) =>
  (value: unknown): value is S["Type"] =>
    Schema.is(schema)(value);

const optionalMatch = (value: string | null, pattern: RegExp) =>
  value === null || pattern.test(value);

interface SavedFunnel {
  readonly id: string;
  readonly name: string;
  readonly definition: typeof FunnelDefinition.Type;
  readonly createdAt: number;
  readonly createdBy: string;
}

export const makeAnalytics = (options: { readonly empty: boolean }) => {
  const today = new Date().toISOString().slice(0, 10);
  const seed = options.empty
    ? { users: [], flags: [], events: [], details: [] }
    : makeSeed({ today });
  const { events, flags, details } = seed;
  let saved: ReadonlyArray<SavedFunnel> = [];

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

  const funnel = (search: URLSearchParams) => {
    const definition = {
      steps: (search.get("steps") ?? "").split(","),
      window: search.get("window"),
      unit: search.get("unit"),
    };
    const range = search.get("range") ?? undefined;
    const split = search.get("split");
    if (!decodes(FunnelDefinition)(definition)) return invalid;
    if (range !== undefined && !decodes(FunnelRange)(range)) return invalid;
    if (!optionalMatch(split, EXPERIMENT_KEY)) return invalid;
    return ok(buildFunnel(events, flags, today, definition, { range, split: split ?? undefined }));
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

  const saveFunnel = (body: unknown): Answer => {
    const input = (body ?? {}) as { readonly name?: unknown; readonly definition?: unknown };
    const name = typeof input.name === "string" ? input.name : "";
    const named = name !== "" && name.trim() === name && name.length <= NAME_LIMIT;
    if (!named || !decodes(FunnelDefinition)(input.definition)) return invalid;
    const funnel: SavedFunnel = {
      id: crypto.randomUUID(),
      name,
      definition: input.definition,
      createdAt: Date.now(),
      createdBy: "owner@example.com",
    };
    saved = [funnel, ...saved];
    return { status: 201, body: funnel };
  };

  const deleteFunnel = (id: string): Answer => {
    if (!FUNNEL_ID.test(id)) return invalid;
    if (!saved.some((funnel) => funnel.id === id))
      return { status: 404, body: { error: "not-found" } };
    saved = saved.filter((funnel) => funnel.id !== id);
    return { status: 204 };
  };

  /** The answer to an analytics route, or null for a path this module doesn't serve. */
  return (method: string, url: URL, body: unknown): Answer | null => {
    const route = `${method} ${url.pathname}`;
    switch (route) {
      case "GET /admin/api/overview":
        return overview(url.searchParams);
      case "GET /admin/api/app-events":
        return appEvents(url.searchParams);
      case "GET /admin/api/retention":
        return retention(url.searchParams);
      case "GET /admin/api/funnel":
        return funnel(url.searchParams);
      case "GET /admin/api/funnels":
        return ok({ funnels: saved, events: funnelEventNames });
      case "POST /admin/api/funnels":
        return saveFunnel(body);
      case "GET /admin/api/trends":
        return trends(url.searchParams);
      case "GET /admin/api/features":
        return features(url.searchParams);
    }
    const remove = url.pathname.match(/^\/admin\/api\/funnels\/([^/]+)$/);
    if (method === "DELETE" && remove !== null) return deleteFunnel(remove[1] ?? "");
    return null;
  };
};
