import { Layer } from "effect";
import { HttpRouter } from "effect/http";
import { describe, expect, it } from "vitest";
import { freshSlug, quizAs } from "@billet/backend-flows/test/quiz-fixture";
import { AdminPanelRoutes } from "../src/admin-panel-api-live.ts";
import { quietPanelServices } from "./panel-stand-ins.ts";

const origin = "https://admin.test";

const flowsAdminApi = {
  flows: "/admin/api/flows",
  flow: "/admin/api/flows/:slug",
  draft: "/admin/api/flows/:slug/draft",
  publish: "/admin/api/flows/:slug/publish",
  rollback: "/admin/api/flows/:slug/rollback",
  live: "/admin/api/flows/:slug/live",
  version: "/admin/api/flows/:slug/versions/:version",
  counts: "/admin/api/flows/:slug/counts",
  history: "/admin/api/flow-history",
};

const setup = () => {
  const app = HttpRouter.toWebHandler(AdminPanelRoutes.pipe(Layer.provide(quietPanelServices())), {
    disableLogger: true,
  });
  const call = async (method: string, path: string, body?: unknown) => {
    const response = await app.handler(
      new Request(`${origin}${path}`, {
        method,
        headers: { "content-type": "application/json" },
        ...(body === undefined ? {} : { body: JSON.stringify(body) }),
      }),
    );
    return { status: response.status, body: (await response.json()) as Record<string, unknown> };
  };
  return { call };
};

const pathOf = (template: string, slug: string, version?: number) =>
  template.replace(":slug", slug).replace(":version", String(version ?? 0));

describe("the admin's web flow routes", () => {
  it("creates, saves, publishes and lists a flow under the Access email", async () => {
    const { call } = setup();
    const definition = quizAs(freshSlug());
    const made = await call("POST", flowsAdminApi.flows, { title: "Couples", definition });
    expect(made.status).toBe(201);
    expect(made.body).toMatchObject({
      problems: [],
      flow: { revision: 1, createdBy: "owner@example.com" },
    });

    const saved = await call("PUT", pathOf(flowsAdminApi.draft, definition.slug), {
      title: "Couples quiz",
      definition: { ...definition, theme: "dusk" },
      expectedRevision: 1,
    });
    expect(saved.status).toBe(200);

    const published = await call("POST", pathOf(flowsAdminApi.publish, definition.slug), {
      expectedRevision: 2,
    });
    expect(published.body).toMatchObject({ live: [{ version: 1, weight: 100 }], latest: 1 });

    const listed = await call("GET", flowsAdminApi.flows);
    expect(listed.body["flows"]).toMatchObject([{ slug: definition.slug, title: "Couples quiz" }]);

    const version = await call("GET", pathOf(flowsAdminApi.version, definition.slug, 1));
    expect(version.body).toMatchObject({ status: "published", definition: { theme: "dusk" } });

    const history = await call("GET", `${flowsAdminApi.history}?slug=${definition.slug}`);
    expect(
      (history.body["changes"] as Array<{ action: string }>).map(({ action }) => action),
    ).toEqual(["publish", "save", "create"]);
  });

  it("says why a definition does not fit the schema", async () => {
    const { call } = setup();
    const definition = quizAs(freshSlug());
    const refused = await call("POST", flowsAdminApi.flows, {
      title: "Couples",
      definition: { ...definition, ageRule: "from-13" },
    });
    expect(refused.status).toBe(400);
    expect(refused.body["message"]).toContain("The flow does not fit its schema");
    expect(refused.body["message"]).toContain("ageRule");
  });

  it("lists the problems that stop a publish, by step", async () => {
    const { call } = setup();
    const definition = { ...quizAs(freshSlug()), disclaimer: "Just for fun." };
    await call("POST", flowsAdminApi.flows, { title: "Couples", definition });
    const refused = await call("POST", pathOf(flowsAdminApi.publish, definition.slug), {
      expectedRevision: 1,
    });
    expect(refused.status).toBe(400);
    expect(refused.body).toMatchObject({
      _tag: "FlowHasProblems",
      problems: [{ rule: "disclaimer" }],
    });
  });

  it("refuses a save against an old revision with the current one", async () => {
    const { call } = setup();
    const definition = quizAs(freshSlug());
    await call("POST", flowsAdminApi.flows, { title: "Couples", definition });
    const save = (expectedRevision: number) =>
      call("PUT", pathOf(flowsAdminApi.draft, definition.slug), {
        title: "Couples",
        definition,
        expectedRevision,
      });
    expect((await save(1)).status).toBe(200);
    const stale = await save(1);
    expect(stale.status).toBe(409);
    expect(stale.body).toMatchObject({ _tag: "Conflict", current: 2 });
  });

  it("splits visitors between published versions and refuses an unpublished one", async () => {
    const { call } = setup();
    const definition = quizAs(freshSlug());
    await call("POST", flowsAdminApi.flows, { title: "Couples", definition });
    await call("POST", pathOf(flowsAdminApi.publish, definition.slug), { expectedRevision: 1 });
    await call("PUT", pathOf(flowsAdminApi.draft, definition.slug), {
      title: "Couples",
      definition,
      expectedRevision: 2,
    });
    await call("POST", pathOf(flowsAdminApi.publish, definition.slug), { expectedRevision: 3 });
    const split = await call("PUT", pathOf(flowsAdminApi.live, definition.slug), {
      live: [
        { version: 1, weight: 50 },
        { version: 2, weight: 50 },
      ],
      expectedRevision: 4,
    });
    expect(split.status).toBe(200);
    const unknown = await call("PUT", pathOf(flowsAdminApi.live, definition.slug), {
      live: [{ version: 3, weight: 100 }],
      expectedRevision: 5,
    });
    expect(unknown.status).toBe(400);
    expect(unknown.body["message"]).toBe("v3 is not a published version.");
    const back = await call("POST", pathOf(flowsAdminApi.rollback, definition.slug), {
      version: 1,
      expectedRevision: 5,
    });
    expect(back.body).toMatchObject({ live: [{ version: 1, weight: 100 }] });
  });

  it("serves the draft for the preview and the counts of a range", async () => {
    const { call } = setup();
    const definition = quizAs(freshSlug());
    await call("POST", flowsAdminApi.flows, { title: "Couples", definition });
    const draft = await call("GET", pathOf(flowsAdminApi.draft, definition.slug));
    expect(draft.body).toMatchObject({ slug: definition.slug, ageRule: "from-16" });
    const counts = await call("GET", `${pathOf(flowsAdminApi.counts, definition.slug)}?days=7`);
    expect(counts.body).toEqual({ days: 7, steps: [] });
    const missing = await call("GET", pathOf(flowsAdminApi.flow, freshSlug()));
    expect(missing.status).toBe(404);
  });
});
