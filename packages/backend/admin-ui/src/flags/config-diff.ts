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

export const showValue = (value: unknown): string =>
  value === undefined ? "—" : typeof value === "string" ? value : JSON.stringify(value);
