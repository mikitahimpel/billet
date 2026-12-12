import { Effect } from "effect";
import {
  eventIdWindowDays,
  type MetricOccurrence,
  type MetricsRepository,
  type StoredDetail,
  type StoredInstall,
  type StoredMetric,
} from "../src/metrics-repository.ts";

const dayMillis = 86_400_000;

/** The test double for `MetricsRepository`. Single-threaded, so each method is trivially atomic. */
export const makeInMemoryMetricsRepository = () => {
  const rows = new Map<string, StoredMetric>();
  const details = new Map<string, StoredDetail>();
  const installs = new Map<string, StoredInstall>();
  /** `userId/eventId` to when it was counted. */
  const eventIds = new Map<string, number>();
  const countDetail = (name: StoredDetail["name"], detail: string, day: string, value: number) => {
    const key = [name, detail, day].join("/");
    const counted = details.get(key);
    details.set(
      key,
      counted === undefined
        ? { name, detail, day, count: 1, total: value }
        : { ...counted, count: counted.count + 1, total: counted.total + value },
    );
  };
  const wasCounted = ({ userId, eventId, at }: MetricOccurrence): boolean => {
    if (eventId === undefined) return false;
    const seenAt = eventIds.get(`${userId}/${eventId}`);
    return seenAt !== undefined && seenAt > at - eventIdWindowDays * dayMillis;
  };
  const remember = ({ userId, eventId, at }: MetricOccurrence) => {
    if (eventId !== undefined) eventIds.set(`${userId}/${eventId}`, at);
  };
  const repository: MetricsRepository["Service"] = {
    recordDetail: ({ name, detail, at }) =>
      Effect.sync(() => countDetail(name, detail, new Date(at).toISOString().slice(0, 10), 0)),
    recordInstall: (install) =>
      Effect.sync(() => {
        if (!installs.has(install.installId)) installs.set(install.installId, install);
      }),
    installs: Effect.sync(() => [...installs.values()].toSorted((a, b) => a.at - b.at)),
    recordMany: (occurrences) =>
      Effect.gen(function* () {
        const counted: Array<MetricOccurrence> = [];
        for (const occurrence of occurrences) {
          if (wasCounted(occurrence)) continue;
          remember(occurrence);
          yield* repository.record(occurrence);
          counted.push(occurrence);
        }
        return counted;
      }),
    record: ({ pairId, userId, name, at, detail, value, client }) =>
      Effect.sync(() => {
        const day = new Date(at).toISOString().slice(0, 10);
        const key = [pairId, userId, name, day].join("/");
        const existing = rows.get(key);
        rows.set(
          key,
          existing === undefined
            ? {
                pairId,
                userId,
                name,
                day,
                count: 1,
                firstAt: at,
                lastAt: at,
                appVersion: client?.appVersion ?? null,
                os: client?.os ?? null,
              }
            : {
                ...existing,
                count: existing.count + 1,
                lastAt: Math.max(existing.lastAt, at),
                appVersion: client?.appVersion ?? existing.appVersion,
                os: client?.os ?? existing.os,
              },
        );
        if (detail === undefined) return;
        countDetail(name, detail, day, value ?? 0);
      }),
    all: Effect.sync(() => [...rows.values()].toSorted((a, b) => a.day.localeCompare(b.day))),
    details: Effect.sync(() =>
      [...details.values()].toSorted((a, b) => a.day.localeCompare(b.day)),
    ),
  };
  return { repository, rows, details, installs };
};
