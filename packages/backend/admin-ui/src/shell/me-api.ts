import { Query } from "@effect/ui";
import { Effect, Schema } from "effect";
import { HttpClient } from "effect/http";
import { AdminApiError, getJson } from "../ui/admin-http.ts";

/** Who Access let in, and the stage the Worker was deployed as (`dev`, `stage`, `prod`). */
export const Me = Schema.Struct({ email: Schema.String, environment: Schema.String });
export type Me = typeof Me.Type;

export const PanelTag = Query.Tag("panel");

export class GetMe extends Query.Service<GetMe>()("admin/GetMe", {
  success: Me,
  error: AdminApiError,
  staleTime: "Infinity",
  tags: [PanelTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return () => getJson(client, "/admin/api/me", Me);
    }),
  );
}
