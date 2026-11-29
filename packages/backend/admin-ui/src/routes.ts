import { Route } from "@effect/ui";
import { ExperimentKey } from "@billet/contracts-domain/flags";

export const AdminRoute = Route.union({
  Flags: Route.make("/admin/next/"),
  Flag: Route.make("/admin/next/flags/:key", { params: { key: ExperimentKey } }),
  NotFound: Route.make("/*"),
});
export type AdminRoute = typeof AdminRoute.Type;
