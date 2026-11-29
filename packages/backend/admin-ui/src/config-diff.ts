import type { FlagConfig } from "@billet/backend-flags/flag-config";

export interface FieldChange {
  readonly field: string;
  readonly before: string;
  readonly after: string;
}

const show = (value: unknown): string =>
  value === undefined ? "—" : typeof value === "string" ? value : JSON.stringify(value);

/** Field by field, weights per variant, in the order the form shows them. */
export const diffConfig = (before: FlagConfig, after: FlagConfig): ReadonlyArray<FieldChange> => {
  const changes: Array<FieldChange> = [];
  const compare = (field: string, a: unknown, b: unknown) => {
    if (show(a) !== show(b)) changes.push({ field, before: show(a), after: show(b) });
  };
  compare("description", before.description, after.description);
  compare("status", before.status, after.status);
  compare("killed", before.killed, after.killed);
  compare("default", before.default, after.default);
  compare("exposure", before.exposure, after.exposure);
  const weights = (config: FlagConfig) => new Map<string, number>(Object.entries(config.weights));
  const left = weights(before);
  const right = weights(after);
  for (const variant of new Set([...left.keys(), ...right.keys()])) {
    compare(`weight ${variant}`, left.get(variant), right.get(variant));
  }
  compare("targeting", before.targeting, after.targeting);
  return changes;
};
