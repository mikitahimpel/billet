import type { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import type { FlagItem } from "@billet/contracts-admin-api/experiments";
import { type FlagConfig } from "@billet/contracts-domain/flag-config";

export const config: FlagConfig = {
  description: "Which Home the pair sees",
  weights: { ["classic" as VariantId]: 50, ["immersive" as VariantId]: 50 },
  default: "classic" as VariantId,
  exposure: 100,
  status: "running",
  killed: false,
  targeting: {},
};

export const flagItem = (overrides: Partial<FlagItem> = {}): FlagItem => ({
  key: "home-layout" as ExperimentKey,
  kind: "flag",
  variants: ["classic" as VariantId, "immersive" as VariantId],
  config,
  version: 3,
  updatedAt: Date.UTC(2026, 10, 20),
  updatedBy: "owner@example.com",
  ...overrides,
});
