import { afterEach, describe, expect, it, vi } from "vitest";
import { onRequest } from "../functions/_middleware.js";
import { appStoreUrl, eventsApi } from "../src/config.ts";

const safari =
  "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) " +
  "Version/26.1 Mobile/15E148 Safari/604.1";

/** A Pages context whose assets answer one HTML page, and whose later work is collected. */
const contextOf = (url: string, headers: Record<string, string> = {}) => {
  const later: Array<Promise<unknown>> = [];
  const request = new Request(url, { headers: { "user-agent": safari, ...headers } });
  const html = new Response("<!doctype html><title>x</title>", {
    headers: { "content-type": "text/html; charset=utf-8" },
  });
  return {
    later,
    context: {
      request,
      env: { ASSETS: { fetch: async () => html.clone() } },
      next: async () => new Response("next"),
      waitUntil: (promise: Promise<unknown>) => void later.push(promise),
    },
  };
};

const sentBodies = (send: ReturnType<typeof vi.fn>) =>
  send.mock.calls.map(([url, init]) => {
    expect(url).toBe(`${eventsApi}/v1/web/events`);
    return JSON.parse((init as RequestInit).body as string);
  });

afterEach(() => vi.unstubAllGlobals());

describe("the site's counting", () => {
  it("counts a page served as HTML on ourio.app, after the response", async () => {
    const send = vi.fn(async () => new Response(null, { status: 204 }));
    vi.stubGlobal("fetch", send);
    const { context, later } = contextOf("https://ourio.app/faq/?utm_source=reddit");
    const response = await onRequest(context);
    expect(response.status).toBe(200);
    await Promise.all(later);
    expect(sentBodies(send)).toEqual([
      { events: [{ name: "WebPageViewed", path: "/faq/", utmSource: "reddit", device: "ios" }] },
    ]);
  });

  it("sends nothing for Global Privacy Control or the pages.dev staging host", async () => {
    const send = vi.fn(async () => new Response(null, { status: 204 }));
    vi.stubGlobal("fetch", send);
    for (const { context, later } of [
      contextOf("https://ourio.app/", { "sec-gpc": "1" }),
      contextOf("https://ourio-landing.pages.dev/"),
    ]) {
      await onRequest(context);
      await Promise.all(later);
    }
    expect(send).not.toHaveBeenCalled();
  });

  it("counts an App Store tap with the page it was on and redirects to the listing", async () => {
    const send = vi.fn(async () => new Response(null, { status: 204 }));
    vi.stubGlobal("fetch", send);
    const { context, later } = contextOf("https://ourio.app/go/app-store/?where=header", {
      referer: "https://ourio.app/features/?ct=bio1",
    });
    const response = await onRequest(context);
    expect(response.status).toBe(302);
    // No provider token yet, so the listing is opened without the campaign.
    expect(response.headers.get("location")).toBe(appStoreUrl);
    await Promise.all(later);
    expect(sentBodies(send)).toEqual([
      {
        events: [
          {
            name: "WebAppStoreClicked",
            path: "/features/",
            place: "header",
            campaign: "bio1",
            device: "ios",
          },
        ],
      },
    ]);
  });
});
