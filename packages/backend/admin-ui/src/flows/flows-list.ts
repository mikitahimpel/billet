import { type LiveVariant } from "@billet/contracts-flows/live-variants";

/** "v3", "v2 50% · v3 50%", or "Not live" before the first publish. */
export const liveText = (live: ReadonlyArray<LiveVariant> | null): string => {
  if (live === null || live.length === 0) return "Not live";
  if (live.length === 1) return `v${live[0]?.version}`;
  return live.map(({ version, weight }) => `v${version} ${weight}%`).join(" · ");
};

export type FlowState = "live" | "split" | "draft-only";

export const flowState = (live: ReadonlyArray<LiveVariant> | null): FlowState => {
  if (live === null || live.length === 0) return "draft-only";
  return live.length === 1 ? "live" : "split";
};

/** Weights are whole percents; the split must add up to all visitors. */
const ALL_VISITORS = 100;
const MAX_VARIANTS = 4;

/** The variant rows the form holds: a version and its weight as typed. */
export interface VariantDraft {
  readonly version: number;
  readonly weight: string;
}

export type VariantsCheck =
  | { readonly _tag: "Valid"; readonly live: ReadonlyArray<LiveVariant> }
  | { readonly _tag: "Invalid"; readonly message: string };

/** The split as the Worker takes it, or why not; the Worker checks the versions are published. */
export const checkVariants = (rows: ReadonlyArray<VariantDraft>): VariantsCheck => {
  if (rows.length === 0) return { _tag: "Invalid", message: "Pick at least one version." };
  if (rows.length > MAX_VARIANTS) {
    return { _tag: "Invalid", message: `At most ${MAX_VARIANTS} versions at once.` };
  }
  if (new Set(rows.map(({ version }) => version)).size !== rows.length) {
    return { _tag: "Invalid", message: "Each version can be in the split once." };
  }
  const live: Array<LiveVariant> = [];
  for (const { version, weight } of rows) {
    const value = Number(weight.trim());
    if (!Number.isInteger(value) || value < 1 || value > ALL_VISITORS) {
      return { _tag: "Invalid", message: `v${version}: a weight is a whole percent, 1 to 100.` };
    }
    live.push({ version, weight: value });
  }
  const total = live.reduce((sum, { weight }) => sum + weight, 0);
  if (total !== ALL_VISITORS) {
    return { _tag: "Invalid", message: `The weights add up to ${total}%, not 100%.` };
  }
  return { _tag: "Valid", live };
};

/** An even split of the picked versions, the remainder on the first. */
export const evenSplit = (versions: ReadonlyArray<number>): ReadonlyArray<VariantDraft> => {
  const share = Math.floor(ALL_VISITORS / Math.max(versions.length, 1));
  const rest = ALL_VISITORS - share * versions.length;
  return versions.map((version, index) => ({
    version,
    weight: String(index === 0 ? share + rest : share),
  }));
};
