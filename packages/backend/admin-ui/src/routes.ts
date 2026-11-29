import { Route } from "@effect/ui";
import { ExperimentKey } from "@billet/contracts-domain/flags";

export const AdminRoute = Route.union({
  Flags: Route.make("/admin/next/"),
  Flag: Route.make("/admin/next/flags/:key", { params: { key: ExperimentKey } }),
  /** Only under the panel's base: the router leaves any path it can't parse to the browser, so
   * the old panel's links load it in full. */
  NotFound: Route.make("/admin/next/*"),
});
export type AdminRoute = typeof AdminRoute.Type;

/** Pages not ported yet open in the old panel, which keeps its hash routes. */
export const oldPanel = (hash = "") => `/admin/${hash === "" ? "" : `#/${hash}`}`;
