import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { acceptedWebEventsOf, WebEvent } from "../src/web-event.ts";
import {
  appStoreClickOf,
  appStoreUrlOf,
  deviceOf,
  isCounted,
  pageViewOf,
  referrerOf,
  tagOf,
  type WebRequest,
} from "../src/web-tracker.ts";

const site = "ourio.app";
const safari =
  "Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) " +
  "Version/26.1 Mobile/15E148 Safari/604.1";

const requestOf = (
  url: string,
  headers: Record<string, string> = {},
  extra: Partial<WebRequest> = {},
): WebRequest => {
  const all = new Headers({ "user-agent": safari, ...headers });
  return { url, method: "GET", headers: all, country: "FR", ...extra };
};

const valid = Schema.decodeUnknownSync(WebEvent);

describe("isCounted", () => {
  it("counts a person's GET on the site", () => {
    expect(isCounted(requestOf("https://ourio.app/faq/"), site)).toBe(true);
  });

  it("counts nothing for Do Not Track or Global Privacy Control", () => {
    expect(isCounted(requestOf("https://ourio.app/", { dnt: "1" }), site)).toBe(false);
    expect(isCounted(requestOf("https://ourio.app/", { "sec-gpc": "1" }), site)).toBe(false);
  });

  it("counts no bot, prefetch, other host, POST or opted-out visit", () => {
    const bot = { "user-agent": "Googlebot/2.1 (+http://www.google.com/bot.html)" };
    expect(isCounted(requestOf("https://ourio.app/", bot), site)).toBe(false);
    expect(isCounted(requestOf("https://ourio.app/", { "sec-purpose": "prefetch" }), site)).toBe(
      false,
    );
    expect(isCounted(requestOf("https://ourio-landing.pages.dev/"), site)).toBe(false);
    expect(isCounted(requestOf("https://ourio.app/", {}, { method: "POST" }), site)).toBe(false);
    expect(isCounted(requestOf("https://ourio.app/?notrack=1"), site)).toBe(false);
  });
});

describe("pageViewOf", () => {
  it("keeps the path, the other site's host and the tags, and nothing else", () => {
    const event = pageViewOf(
      requestOf(
        "https://ourio.app/Features/Notes/?utm_source=TikTok&utm_medium=social&utm_campaign=Launch Week&ct=bio1&email=a@b.c",
        { referer: "https://www.tiktok.com/@ourio?lang=en" },
      ),
      site,
    );
    expect(valid(event)).toEqual({
      name: "WebPageViewed",
      path: "/features/notes/",
      referrer: "www.tiktok.com",
      utmSource: "tiktok",
      utmMedium: "social",
      utmCampaign: "launch-week",
      campaign: "bio1",
      country: "FR",
      device: "ios",
    });
  });

  it("has no referrer for the site's own pages", () => {
    const event = pageViewOf(
      requestOf("https://ourio.app/faq/", { referer: "https://ourio.app/" }),
      site,
    );
    expect(event).not.toHaveProperty("referrer");
  });
});

describe("appStoreClickOf", () => {
  it("takes the page and its tags from the page the tap was on", () => {
    const event = appStoreClickOf(
      requestOf("https://ourio.app/go/app-store/?where=hero", {
        referer: "https://ourio.app/?utm_source=reddit&ct=r1",
      }),
      site,
      "hero",
    );
    expect(valid(event)).toEqual({
      name: "WebAppStoreClicked",
      path: "/",
      place: "hero",
      utmSource: "reddit",
      campaign: "r1",
      country: "FR",
      device: "ios",
    });
  });
});

describe("helpers", () => {
  it("makes a tag of anything, or nothing", () => {
    expect(tagOf("  Spring Sale!! ")).toBe("spring-sale");
    expect(tagOf("!!!")).toBeUndefined();
    expect(tagOf("x".repeat(60))).toHaveLength(40);
  });

  it("refuses a referrer that isn't a web address", () => {
    expect(referrerOf("android-app://com.google.android.gm/", site)).toBeUndefined();
    expect(referrerOf("not a url", site)).toBeUndefined();
    expect(referrerOf("https://sub.ourio.app/x", site)).toBeUndefined();
  });

  it("names the kind of device only", () => {
    expect(deviceOf(safari)).toBe("ios");
    expect(deviceOf("Mozilla/5.0 (Linux; Android 15)")).toBe("android");
    expect(deviceOf("Mozilla/5.0 (Windows NT 10.0; Win64; x64)")).toBe("desktop");
    expect(deviceOf("")).toBe("other");
  });

  it("carries the campaign to the App Store only with the provider token", () => {
    const listing = "https://apps.apple.com/app/id1";
    expect(appStoreUrlOf(listing, "bio1", null)).toBe(listing);
    expect(appStoreUrlOf(listing, "bio1", "123")).toBe(`${listing}?pt=123&ct=bio1`);
  });

  it("skips an event the schema refuses and keeps the rest", () => {
    const good = { name: "WebPageViewed", path: "/", device: "ios" };
    const { accepted, skipped } = acceptedWebEventsOf({
      events: [good, { ...good, path: "faq" }, { ...good, referrer: "https://x.com/" }],
    });
    expect(accepted).toEqual([good]);
    expect(skipped).toBe(2);
  });
});
