// Apart from the routes, so the panel's bundle takes the paths without the Worker's code.
/** The Web flows page's paths (docs/web-flows.md#the-admin-editor). */
export const flowsAdminApi = {
  flows: "/admin/api/flows",
  flow: "/admin/api/flows/:slug",
  /** The definition the editor opens, for the preview frame. */
  draft: "/admin/api/flows/:slug/draft",
  publish: "/admin/api/flows/:slug/publish",
  rollback: "/admin/api/flows/:slug/rollback",
  live: "/admin/api/flows/:slug/live",
  version: "/admin/api/flows/:slug/versions/:version",
  counts: "/admin/api/flows/:slug/counts",
  history: "/admin/api/flow-history",
} as const;
