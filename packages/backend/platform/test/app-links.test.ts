import { createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { respondApi } from "../src/api-fetch.ts";
import { appStoreUrl, codeOfInviteLink, respondAppLink } from "../src/app-links.ts";
import { limits } from "../src/rate-limit.ts";
import { resetDirectory } from "./directory-migrations.ts";
import { testExperiments } from "./test-experiments.ts";

describe("Universal Links", () => {
  it("serves the association file for invite links, to both apps", async () => {
    const response = respondAppLink("/.well-known/apple-app-site-association");
    expect(response?.status).toBe(200);
    expect(response?.headers.get("content-type")).toBe("application/json");
    expect(await response?.json()).toEqual({
      applinks: {
        details: [
          {
            appIDs: ["2666YPBJTB.com.ourio.app", "2666YPBJTB.com.mikitahimpel.billet"],
            components: [{ "/": "/i/*" }],
          },
        ],
      },
    });
  });

  it.each([
    ["/i/K7QM4R2XHP", "K7QM4R2XHP"],
    ["/i/k7qm4r2xhp", "K7QM4R2XHP"],
    ["/i/K7QM4-R2XHP", "K7QM4R2XHP"],
    ["/i/K7QM4R2XH0", undefined],
    ["/i/K7QM4", undefined],
    ["/i/K7QM4--R2XHP", undefined],
    ["/i/K7QM4R2XHPX", undefined],
    ["/i/", undefined],
  ])("reads %s as %s", (path, code) => {
    expect(codeOfInviteLink(path)).toBe(code);
  });

  it("shows a well-formed code grouped, with a copy button, and a broken one without a code", async () => {
    const page = await respondAppLink("/i/k7qm4-r2xhp")?.text();
    expect(page).toContain("<code>K7QM4 R2XHP</code>");
    expect(page).toContain('writeText("K7QM4R2XHP")');

    const broken = respondAppLink("/i/<script>");
    expect(broken?.status).toBe(200);
    const text = await broken?.text();
    expect(text).toContain("This invite link is broken");
    expect(text).not.toContain("<code>");
    expect(text).not.toContain("<script>");
    expect(text).toContain(`href="${appStoreUrl}"`);
    expect(text).not.toContain("ourio://");
  });

  it("sends someone without Ourio to the App Store, and opens the app for someone who has it", async () => {
    expect(appStoreUrl).toBe("https://apps.apple.com/app/id6832707480");
    const page = (await respondAppLink("/i/K7QM4R2XHP")?.text()) ?? "";
    expect(page).toContain(`<a class="primary" id="get" href="${appStoreUrl}">`);
    expect(page).toContain('href="ourio://invite/K7QM4R2XHP"');
    expect(page).toContain(
      '<meta name="apple-itunes-app" content="app-id=6832707480, app-argument=ourio://invite/K7QM4R2XHP">',
    );
    expect(page).toContain('<meta property="og:title" content="Join me in Ourio">');
  });

  it("copies the link before the App Store, for the app's first launch to find", async () => {
    const page = (await respondAppLink("/i/K7QM4R2XHP")?.text()) ?? "";
    expect(page).toContain('id="get"');
    expect(page).toContain('writeText(location.origin + "/i/K7QM4R2XHP")');
  });

  it("keeps the page out of caches and search", () => {
    const headers = respondAppLink("/i/K7QM4R2XHP")?.headers;
    expect(headers?.get("cache-control")).toBe("no-store");
    expect(headers?.get("x-robots-tag")).toBe("noindex");
    expect(headers?.get("content-type")).toBe("text/html; charset=utf-8");
    expect(headers?.get("content-security-policy")).toContain("default-src 'none'");
  });

  it("leaves other paths alone", () => {
    expect(respondAppLink("/i/K7QM4R2XHP/more")).toBeUndefined();
    expect(respondAppLink("/")).toBeUndefined();
  });

  it("sends a claim link to the App Store and keeps it out of the association file", async () => {
    const response = respondAppLink("/c/K7QM4R2XHP");
    expect(response?.status).toBe(302);
    expect(response?.headers.get("location")).toBe(appStoreUrl);
    expect(response?.headers.get("cache-control")).toBe("no-store");
    expect(response?.headers.get("referrer-policy")).toBe("no-referrer");
    expect(await response?.text()).toBe("");
    expect(respondAppLink("/c/K7QM4R2XHP/more")).toBeUndefined();
    const association = await respondAppLink("/.well-known/apple-app-site-association")?.text();
    expect(association).not.toContain("/c/");
  });
});

describe("an invite link through the Worker", () => {
  const code = "K7QM4R2XHP";
  const lines: Array<string> = [];

  beforeEach(async () => {
    await resetDirectory();
    lines.length = 0;
    for (const level of ["log", "info", "warn", "error", "debug"] as const) {
      vi.spyOn(console, level).mockImplementation((...args: unknown[]) => {
        lines.push(
          args.map((arg) => (typeof arg === "string" ? arg : JSON.stringify(arg))).join(" "),
        );
      });
    }
  });

  afterEach(() => {
    vi.restoreAllMocks();
  });

  // Records every statement the Worker sends to the directory.
  const watched = () => {
    const statements: Array<string> = [];
    const db = new Proxy(env.DB, {
      get: (target, key) =>
        key === "prepare"
          ? (sql: string) => {
              statements.push(sql);
              return target.prepare(sql);
            }
          : Reflect.get(target, key, target),
    });
    return { statements, env: { ...env, DB: db } };
  };

  const open = async (workerEnv: typeof env, ip = "203.0.113.7") => {
    const ctx = createExecutionContext();
    const response = await respondApi(
      new Request(`https://billet.test/i/${code}`, { headers: { "cf-connecting-ip": ip } }),
      workerEnv,
      ctx,
      testExperiments,
    );
    await waitOnExecutionContext(ctx);
    return response;
  };

  it("answers with the page, touches no invite, and logs nothing with the code", async () => {
    const { statements, env: workerEnv } = watched();
    const response = await open(workerEnv);
    expect(response.status).toBe(200);
    expect(await response.text()).toContain("K7QM4 R2XHP");
    expect(statements.length).toBeGreaterThan(0);
    // The rate limit, and the page's one count in `event_details`, apart from anyone.
    expect(
      statements.every((sql) => sql.includes("rate_limits") || sql.includes("event_details")),
    ).toBe(true);
    expect(statements.filter((sql) => sql.includes("event_details"))).toHaveLength(1);
    expect(lines.filter((line) => line.includes(code))).toEqual([]);
  });

  it("is rate limited per caller", async () => {
    for (let i = 0; i < limits.links; i++) expect((await open(env)).status).toBe(200);
    const refused = await open(env);
    expect(refused.status).toBe(429);
    expect(refused.headers.get("content-type")).toBe("text/plain; charset=utf-8");
    expect((await open(env, "198.51.100.9")).status).toBe(200);
  });
});
