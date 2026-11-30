import type { DiffRow } from "../ui/diff.ts";

export interface FieldChange {
  readonly path: string;
  readonly before: unknown;
  readonly after: unknown;
}

const isRecord = (value: unknown): value is Readonly<Record<string, unknown>> =>
  typeof value === "object" && value !== null && !Array.isArray(value);

/** Nested objects as dotted paths; arrays and scalars are leaves. */
const flatten = (value: unknown, prefix = ""): ReadonlyArray<readonly [string, unknown]> =>
  isRecord(value)
    ? Object.entries(value).flatMap(([key, child]) =>
        flatten(child, prefix === "" ? key : `${prefix}.${key}`),
      )
    : prefix === ""
      ? []
      : [[prefix, value]];

/** Every leaf that differs, as the old panel's review and history showed them. */
export const diffConfig = (before: unknown, after: unknown): ReadonlyArray<FieldChange> => {
  const left = new Map(flatten(before));
  const right = new Map(flatten(after));
  const paths = [...new Set([...left.keys(), ...right.keys()])];
  return paths
    .filter((path) => JSON.stringify(left.get(path)) !== JSON.stringify(right.get(path)))
    .map((path) => ({ path, before: left.get(path), after: right.get(path) }));
};

/** A value as a person reads it: a list as its items, an object as `key: value` pairs. */
export const showValue = (value: unknown): string => {
  if (value === undefined) return "—";
  if (typeof value === "string") return value;
  if (Array.isArray(value)) return value.length === 0 ? "none" : value.map(showValue).join(", ");
  if (isRecord(value)) {
    return Object.entries(value)
      .map(([key, child]) => `${key}: ${showValue(child)}`)
      .join(", ");
  }
  return JSON.stringify(value);
};

/** The diff as the rows `DiffTable` draws; a side the value is missing from is `null`. */
export const diffRows = (before: unknown, after: unknown): ReadonlyArray<DiffRow> =>
  diffConfig(before, after).map((change) => ({
    path: change.path,
    before: change.before === undefined ? null : showValue(change.before),
    after: change.after === undefined ? null : showValue(change.after),
  }));
