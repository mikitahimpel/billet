import { Effect, Option } from "effect";
import { describe, expect, it } from "vitest";
import type { FlowRunStore, StoredCheckout, StoredRun } from "../src/flow-run-store.ts";
import { answersFor, couplesQuiz, freshSlug } from "./quiz-fixture.ts";

const now = 1_800_000_000_000;
const day = 86_400_000;
const fresh = () => crypto.randomUUID().replaceAll("-", "");

const runOf = (flow: string, change: Partial<StoredRun> = {}): StoredRun => ({
  runHash: fresh(),
  flow,
  version: 1,
  role: "first",
  firstRunHash: null,
  ageBand: "18+",
  answers: answersFor(couplesQuiz),
  createdAt: now,
  expiresAt: now + 30 * day,
  ...change,
});

const checkoutOf = (flow: string, runHash: string): StoredCheckout => ({
  referenceHash: fresh(),
  flow,
  version: 1,
  step: "paywall",
  runHash,
  offer: "plus-with-report",
  productId: "com.ourio.app.plus.yearly",
  adult: true,
  provider: "Mock",
  status: "started",
  subscriptionId: null,
  periods: [],
  autoRenew: false,
  expiresAt: null,
  userId: null,
  claimedAt: null,
  createdAt: now,
  updatedAt: now,
});

/** What any `FlowRunStore` must do. Hashes and slugs are fresh per test. */
export const flowRunStoreContract = (name: string, make: () => Promise<FlowRunStore["Service"]>) =>
  describe(`FlowRunStore (${name})`, () => {
    it("keeps a run's answers until they expire, and replaces them on a second save", async () => {
      const store = await make();
      const run = runOf(freshSlug());
      await Effect.runPromise(store.saveRun(run));
      expect(Option.getOrThrow(await Effect.runPromise(store.run(run.runHash, now)))).toEqual(run);
      const again = { ...run, answers: answersFor(couplesQuiz, 1) };
      await Effect.runPromise(store.saveRun(again));
      expect(Option.getOrThrow(await Effect.runPromise(store.run(run.runHash, now)))).toEqual(
        again,
      );
      const late = await Effect.runPromise(store.run(run.runHash, run.expiresAt));
      expect(Option.isNone(late)).toBe(true);
    });

    it("finds the latest partner run of a first run", async () => {
      const store = await make();
      const flow = freshSlug();
      const first = runOf(flow);
      const older = runOf(flow, { role: "partner", firstRunHash: first.runHash });
      const newer = runOf(flow, {
        role: "partner",
        firstRunHash: first.runHash,
        createdAt: now + 1,
      });
      for (const run of [first, older, newer]) await Effect.runPromise(store.saveRun(run));
      const partner = await Effect.runPromise(store.partnerRunOf(first.runHash, now));
      expect(Option.getOrThrow(partner).runHash).toBe(newer.runHash);
    });

    it("deletes a run with the links it made and leaves the partner's own answers", async () => {
      const store = await make();
      const flow = freshSlug();
      const first = runOf(flow);
      const partner = runOf(flow, { role: "partner", firstRunHash: first.runHash });
      const link = {
        tokenHash: fresh(),
        runHash: first.runHash,
        flow,
        version: 1,
        createdAt: now,
        expiresAt: now + day,
      };
      await Effect.runPromise(store.saveRun(first));
      await Effect.runPromise(store.saveRun(partner));
      await Effect.runPromise(store.saveLink(link));
      expect(Option.getOrThrow(await Effect.runPromise(store.link(link.tokenHash, now)))).toEqual(
        link,
      );
      await Effect.runPromise(store.deleteRun(first.runHash));
      expect(Option.isNone(await Effect.runPromise(store.run(first.runHash, now)))).toBe(true);
      expect(Option.isNone(await Effect.runPromise(store.link(link.tokenHash, now)))).toBe(true);
      expect(Option.isSome(await Effect.runPromise(store.run(partner.runHash, now)))).toBe(true);
    });

    it("adds step and option counts per day and reads them from a day on", async () => {
      const store = await make();
      const flow = freshSlug();
      const step = (key: string, dayText: string, count = 1) => ({
        flow,
        version: 1,
        step: "evening",
        key,
        day: dayText,
        count,
      });
      await Effect.runPromise(
        store.countSteps([step("viewed", "2027-01-01"), step("viewed", "2027-01-02")]),
      );
      await Effect.runPromise(store.countSteps([step("viewed", "2027-01-02", 2)]));
      await Effect.runPromise(store.countOptions([step("cook", "2027-01-02")]));
      const steps = await Effect.runPromise(store.stepCounts(flow, "2027-01-02"));
      expect(steps).toEqual([
        { version: 1, step: "evening", event: "viewed", day: "2027-01-02", count: 3 },
      ]);
      const options = await Effect.runPromise(store.optionCounts(flow, "2027-01-01"));
      expect(options).toEqual([
        { version: 1, step: "evening", option: "cook", day: "2027-01-02", count: 1 },
      ]);
    });

    it("stores a checkout whole and finds it by reference and by run", async () => {
      const store = await make();
      const run = runOf(freshSlug());
      const checkout = checkoutOf(run.flow, run.runHash);
      await Effect.runPromise(store.saveCheckout(checkout));
      const paid: StoredCheckout = {
        ...checkout,
        status: "paid",
        subscriptionId: "mock-sub",
        periods: [
          {
            transactionId: "t-1",
            purchasedAt: now,
            expiresAt: now + 7 * day,
            trial: true,
            revokedAt: null,
          },
        ],
        autoRenew: true,
        expiresAt: now + 7 * day,
        userId: "user-1",
        claimedAt: now,
        updatedAt: now + 1,
      };
      await Effect.runPromise(store.saveCheckout(paid));
      expect(
        Option.getOrThrow(await Effect.runPromise(store.checkout(checkout.referenceHash))),
      ).toEqual(paid);
      expect(await Effect.runPromise(store.checkoutsOfRun(run.runHash))).toEqual([paid]);
    });

    it("keeps one claim code per checkout and forgets a spent or expired one", async () => {
      const store = await make();
      const referenceHash = fresh();
      const first = { codeHash: fresh(), referenceHash, createdAt: now, expiresAt: now + day };
      const second = { ...first, codeHash: fresh() };
      await Effect.runPromise(store.saveClaimCode(first));
      await Effect.runPromise(store.saveClaimCode(second));
      expect(Option.isNone(await Effect.runPromise(store.claimCode(first.codeHash, now)))).toBe(
        true,
      );
      expect(Option.isSome(await Effect.runPromise(store.claimCode(second.codeHash, now)))).toBe(
        true,
      );
      expect(
        Option.isNone(await Effect.runPromise(store.claimCode(second.codeHash, second.expiresAt))),
      ).toBe(true);
      await Effect.runPromise(store.deleteClaimCode(second.codeHash));
      expect(Option.isNone(await Effect.runPromise(store.claimCode(second.codeHash, now)))).toBe(
        true,
      );
    });

    it("purges what has expired and keeps checkouts", async () => {
      const store = await make();
      const run = runOf(freshSlug(), { expiresAt: now + day });
      const checkout = checkoutOf(run.flow, run.runHash);
      await Effect.runPromise(store.saveRun(run));
      await Effect.runPromise(store.saveCheckout(checkout));
      await Effect.runPromise(store.purge(now + 2 * day));
      expect(Option.isNone(await Effect.runPromise(store.run(run.runHash, now)))).toBe(true);
      expect(Option.isSome(await Effect.runPromise(store.checkout(checkout.referenceHash)))).toBe(
        true,
      );
    });
  });
