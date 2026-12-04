import { describe, expect, it } from "vitest";
import {
  type FeatureContract,
  moduleEventsOf,
  moduleRoutesOf,
  registeredContracts,
} from "../src/feature-modules.ts";
import { ClientEventName, clientEventRules } from "../src/metrics.ts";

const contract = (key: string, event: string, path: `/v1/${string}`): FeatureContract => ({
  key,
  label: key,
  routes: { [`get-${key}`]: { method: "GET", path } },
  events: { [event]: { rule: { detail: "none" }, label: event } },
});

describe("feature contracts", () => {
  it("gives every registered module's events a rule", () => {
    for (const { events } of registeredContracts) {
      for (const [name, { rule }] of Object.entries(events)) {
        expect(ClientEventName.literals).toContain(name);
        expect(clientEventRules[name as ClientEventName]).toEqual(rule);
      }
    }
  });

  it("lists a module's events, and none once it is left out", () => {
    const listed = moduleEventsOf([contract("fake", "FakeStarted", "/v1/fake")], ["AppOpened"]);
    expect(listed.map(([name]) => name)).toEqual(["FakeStarted"]);
    expect(moduleEventsOf([], ["AppOpened"])).toEqual([]);
  });

  it("refuses an event name that is taken", () => {
    expect(() =>
      moduleEventsOf([contract("fake", "AppOpened", "/v1/fake")], ["AppOpened"]),
    ).toThrow(/twice/);
    expect(() =>
      moduleEventsOf([contract("one", "Same", "/v1/one"), contract("two", "Same", "/v1/two")], []),
    ).toThrow(/twice/);
  });

  it("refuses a route path that is taken", () => {
    expect(() =>
      moduleRoutesOf([contract("one", "One", "/v1/same"), contract("two", "Two", "/v1/same")]),
    ).toThrow(/twice/);
    expect(moduleRoutesOf([contract("one", "One", "/v1/one")])).toEqual({
      "get-one": { method: "GET", path: "/v1/one" },
    });
  });
});
