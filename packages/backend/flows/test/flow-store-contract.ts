import { Effect, Exit, Option } from "effect";
import { describe, expect, it } from "vitest";
import type { FlowStore } from "../src/flow-store.ts";
import { freshSlug, quizAs } from "./quiz-fixture.ts";

const by = "owner@example.com";
const at = 1_800_000_000_000;

/** What any `FlowStore` must do. Each test uses its own slug, so a database can be shared. */
export const flowStoreContract = (name: string, make: () => Promise<FlowStore["Service"]>) =>
  describe(`FlowStore (${name})`, () => {
    const created = async () => {
      const store = await make();
      const slug = freshSlug();
      const definition = quizAs(slug);
      const flow = await Effect.runPromise(
        store.create({ slug, title: "Couples", definition, by, at }),
      );
      return { store, slug, definition, flow };
    };

    it("creates a flow with its first draft and nothing live", async () => {
      const { store, slug, definition, flow } = await created();
      expect(flow).toMatchObject({ slug, title: "Couples", live: null, revision: 1, latest: 0 });
      expect(flow.hasDraft).toBe(true);
      const draft = await Effect.runPromise(store.version(slug, 1));
      expect(Option.getOrThrow(draft)).toMatchObject({ version: 1, status: "draft", definition });
    });

    it("refuses a second flow under the same slug", async () => {
      const { store, slug, definition } = await created();
      const again = await Effect.runPromiseExit(
        store.create({ slug, title: "Again", definition, by, at }),
      );
      expect(Exit.isFailure(again) && JSON.stringify(again.cause)).toContain("FlowExists");
    });

    it("saves a draft against the revision it read and refuses a stale one", async () => {
      const { store, slug, definition } = await created();
      const edited = { ...definition, theme: "dusk" as const };
      const saved = await Effect.runPromise(
        store.saveDraft({
          slug,
          title: "Renamed",
          definition: edited,
          expectedRevision: 1,
          by,
          at,
        }),
      );
      expect(saved).toMatchObject({ title: "Renamed", revision: 2 });
      const stale = await Effect.runPromiseExit(
        store.saveDraft({ slug, title: "Lost", definition, expectedRevision: 1, by, at }),
      );
      expect(Exit.isFailure(stale) && JSON.stringify(stale.cause)).toContain("FlowConflict");
      const draft = Option.getOrThrow(await Effect.runPromise(store.version(slug, 1)));
      expect(draft.definition.theme).toBe("dusk");
    });

    it("publishes the draft as its version, makes it live, and starts the next draft above it", async () => {
      const { store, slug, definition } = await created();
      const published = await Effect.runPromise(
        store.publish({ slug, expectedRevision: 1, by, at: at + 1 }),
      );
      expect(published).toMatchObject({
        live: [{ version: 1, weight: 100 }],
        latest: 1,
        hasDraft: false,
        revision: 2,
      });
      const next = await Effect.runPromise(
        store.saveDraft({ slug, title: "Couples", definition, expectedRevision: 2, by, at }),
      );
      expect(next).toMatchObject({ latest: 1, hasDraft: true });
      const versions = await Effect.runPromise(store.versions(slug));
      expect(versions.map(({ version, status }) => [version, status])).toEqual([
        [2, "draft"],
        [1, "published"],
      ]);
    });

    it("never edits a published version", async () => {
      const { store, slug, definition } = await created();
      await Effect.runPromise(store.publish({ slug, expectedRevision: 1, by, at }));
      await Effect.runPromise(
        store.saveDraft({
          slug,
          title: "Couples",
          definition: { ...definition, theme: "dusk" },
          expectedRevision: 2,
          by,
          at,
        }),
      );
      const first = Option.getOrThrow(await Effect.runPromise(store.version(slug, 1)));
      expect(first).toMatchObject({ status: "published", definition: { theme: "warm" } });
    });

    it("sets variants and rolls back to published versions only", async () => {
      const { store, slug, definition } = await created();
      await Effect.runPromise(store.publish({ slug, expectedRevision: 1, by, at }));
      await Effect.runPromise(
        store.saveDraft({ slug, title: "Couples", definition, expectedRevision: 2, by, at }),
      );
      await Effect.runPromise(store.publish({ slug, expectedRevision: 3, by, at }));
      const live = [
        { version: 1, weight: 50 },
        { version: 2, weight: 50 },
      ];
      const split = await Effect.runPromise(
        store.setLive({ slug, live, action: "variants", expectedRevision: 4, by, at }),
      );
      expect(split.live).toEqual(live);
      const back = await Effect.runPromise(
        store.setLive({
          slug,
          live: [{ version: 1, weight: 100 }],
          action: "rollback",
          expectedRevision: 5,
          by,
          at,
        }),
      );
      expect(back.live).toEqual([{ version: 1, weight: 100 }]);
      const draftLive = await Effect.runPromiseExit(
        store.setLive({
          slug,
          live: [{ version: 9, weight: 100 }],
          action: "variants",
          expectedRevision: 6,
          by,
          at,
        }),
      );
      expect(Exit.isFailure(draftLive)).toBe(true);
    });

    it("logs every change, newest first, with before and after", async () => {
      const { store, slug } = await created();
      await Effect.runPromise(store.publish({ slug, expectedRevision: 1, by, at: at + 5 }));
      const history = await Effect.runPromise(store.history(slug, 10));
      expect(history.map(({ action }) => action)).toEqual(["publish", "create"]);
      expect(history[0]).toMatchObject({
        flow: slug,
        by,
        at: at + 5,
        before: null,
        after: [{ version: 1, weight: 100 }],
      });
    });

    it("lists the flow and finds it by slug", async () => {
      const { store, slug } = await created();
      const list = await Effect.runPromise(store.list);
      expect(list.map((flow) => flow.slug)).toContain(slug);
      expect(Option.isNone(await Effect.runPromise(store.find(freshSlug())))).toBe(true);
    });
  });
