import { Query } from "@effect/ui";
import type { OnboardingStats } from "@billet/backend-onboarding/onboarding-stats";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError, getJson } from "../ui/admin-http.ts";
import type { Decodes } from "../ui/answer.ts";

export const StepKind = Schema.Literals(["Single", "Multi", "Range", "Text", "OpenChoice"]);
export type StepKind = typeof StepKind.Type;

export const OnboardingStep = Schema.Struct({
  id: Schema.String,
  kind: StepKind,
  title: Schema.String,
  native: Schema.Boolean,
  answered: Schema.Number,
  skipped: Schema.Number,
  skipRate: Schema.NullOr(Schema.Number),
  options: Schema.Array(
    Schema.Struct({ id: Schema.String, label: Schema.String, count: Schema.Number }),
  ),
  values: Schema.Array(Schema.Struct({ value: Schema.Number, count: Schema.Number })),
});
export type OnboardingStep = typeof OnboardingStep.Type;

/** `GET /admin/api/onboarding`: counts only; a typed answer (a name) never leaves the Worker. */
export const OnboardingAnswer = Schema.Struct({
  version: Schema.String,
  accounts: Schema.Number,
  steps: Schema.Array(OnboardingStep),
  retired: Schema.Array(Schema.Struct({ stepId: Schema.String, count: Schema.Number })),
});
export type OnboardingAnswer = typeof OnboardingAnswer.Type;

export type OnboardingDecodes = Decodes<OnboardingStats, OnboardingAnswer>;

export class GetOnboarding extends Query.Service<GetOnboarding>()("admin/GetOnboarding", {
  success: OnboardingAnswer,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () => getJson(client, "/admin/api/onboarding", OnboardingAnswer);
    }),
  );
}
