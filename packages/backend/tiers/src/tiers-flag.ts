import type { ExperimentSpec } from "@billet/backend-flags/experiments";

/** The registry key of the `tier-lists` flag (docs/tier-lists.md#flag). */
export const tierListsKey = "tier-lists";

/**
 * Off: every `/v1/tiers*` route answers 404 and the app shows nothing of tier lists. The dev stage
 * ignores it. For a caller with no pair it counts only when on for everyone.
 */
export const tierListsFlag: ExperimentSpec = {
  key: tierListsKey,
  kind: "flag",
  description: "Whether tier lists for two are in the Us tab.",
  variants: { off: 1, on: 0 },
  default: "off",
  exposure: 100,
  status: "draft",
  killed: false,
};
