import { Query } from "@effect/ui";
import { JourneyList, JourneyRange, JourneyReport } from "@billet/contracts-admin-api/journeys";
import { Journey } from "@billet/contracts-journeys/journey";
import { Effect, Schema } from "effect";
import { PanelTag } from "../shell/me-api.ts";
import { AdminApiError } from "../ui/admin-http.ts";
import { AdminClient, asAdminApiError } from "../ui/admin-client.ts";

export class ListJourneys extends Query.Service<ListJourneys>()("admin/ListJourneys", {
  success: JourneyList,
  error: AdminApiError,
  staleTime: "5 minutes",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return () => read.analytics.journeys().pipe(asAdminApiError);
    }),
  );
}

/** A journey from the catalog by its id, or a draft as the JSON a file would hold. */
export const JourneySource = Schema.Union([
  Schema.TaggedStruct("Catalog", { id: Schema.String }),
  Schema.TaggedStruct("Draft", { journey: Journey }),
]);
export type JourneySource = typeof JourneySource.Type;

export class GetJourneyReport extends Query.Service<GetJourneyReport>()("admin/GetJourneyReport", {
  args: {
    source: JourneySource,
    range: JourneyRange,
    breakdown: Schema.optional(Schema.String),
  },
  success: JourneyReport,
  error: AdminApiError,
  staleTime: "30 seconds",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const { read } = yield* AdminClient;
      return ({ source, range, breakdown }) =>
        (source._tag === "Catalog"
          ? read.analytics.journey({ params: { id: source.id }, query: { range, breakdown } })
          : read.analytics.draftJourney({ query: { journey: source.journey, range, breakdown } })
        ).pipe(asAdminApiError);
    }),
  );
}
