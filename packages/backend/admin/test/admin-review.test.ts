import { Layer } from "effect";
import { HttpRouter } from "effect/http";
import { afterAll, describe, expect, it } from "vitest";
import { AdminPanelRoutes } from "../src/admin-panel-api-live.ts";
import { quietPanelServices } from "./panel-stand-ins.ts";

const reviewAdminApi = {
  review: "/admin/api/review",
  code: "/admin/api/review/code",
  revoke: "/admin/api/review/revoke",
  wipe: "/admin/api/review/wipe",
};

const panel = HttpRouter.toWebHandler(AdminPanelRoutes.pipe(Layer.provide(quietPanelServices())), {
  disableLogger: true,
});
afterAll(() => panel.dispose());

const call = async (path: string, method = "GET", body?: unknown) => {
  const response = await panel.handler(
    new Request(`https://api.billet.test${path}`, {
      method,
      ...(body === undefined
        ? {}
        : { body: JSON.stringify(body), headers: { "content-type": "application/json" } }),
    }),
  );
  const text = await response.text();
  return { status: response.status, body: text === "" ? undefined : JSON.parse(text) };
};

describe("the review pair's admin", () => {
  it("issues a code shown once, lists it by its last four, revokes and wipes", async () => {
    const issued = await call(reviewAdminApi.code, "POST", { days: 7 });
    expect(issued.status).toBe(201);
    const code = issued.body.code as string;
    expect(code).toMatch(/^[2-9A-HJ-NP-Z]{26}$/);

    const status = await call(reviewAdminApi.review);
    expect(status.status).toBe(200);
    expect(JSON.stringify(status.body)).not.toContain(code);
    expect(status.body.codes).toMatchObject([
      { lastFour: code.slice(-4), live: true, createdBy: "owner@example.com" },
    ]);

    expect((await call(reviewAdminApi.revoke, "POST")).status).toBe(204);
    expect((await call(reviewAdminApi.wipe, "POST")).status).toBe(204);
    const after = await call(reviewAdminApi.review);
    expect(after.body.codes[0].live).toBe(false);
    expect(after.body.changes.map(({ action }: { action: string }) => action)).toEqual([
      "wipe",
      "revoke",
      "issue",
    ]);
  });

  it.each([[{ days: 0 }], [{ days: 31 }], [{}]])("refuses %j with 400", async (body) => {
    expect((await call(reviewAdminApi.code, "POST", body)).status).toBe(400);
  });
});
