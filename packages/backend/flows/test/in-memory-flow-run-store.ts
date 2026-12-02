import { Effect, Layer, Option } from "effect";
import type { StepEvent } from "@billet/contracts-flows/web-api";
import {
  type CountIncrement,
  FlowRunStore,
  type OptionCountRow,
  type PartnerLink,
  type StepCountRow,
  type StoredCheckout,
  type StoredClaimCode,
  type StoredRun,
} from "../src/flow-run-store.ts";

/** A `FlowRunStore` in memory, for tests of what sits on top of it. */
export const makeInMemoryFlowRunStore = (): FlowRunStore["Service"] => {
  const runs = new Map<string, StoredRun>();
  const links = new Map<string, PartnerLink>();
  const checkouts = new Map<string, StoredCheckout>();
  const codes = new Map<string, StoredClaimCode>();
  const stepCounts = new Map<string, StepCountRow>();
  const optionCounts = new Map<string, OptionCountRow>();

  const live = <A extends { readonly expiresAt: number }>(found: A | undefined, now: number) =>
    Option.filter(Option.fromNullishOr(found), ({ expiresAt }) => expiresAt > now);

  const add = <A extends { count: number }>(
    into: Map<string, A>,
    increments: ReadonlyArray<CountIncrement>,
    rowOf: (increment: CountIncrement) => A,
  ) => {
    for (const increment of increments) {
      const key = [increment.flow, increment.version, increment.step, increment.key, increment.day]
        .map(String)
        .join("\u0000");
      const found = into.get(key);
      into.set(key, { ...rowOf(increment), count: (found?.count ?? 0) + increment.count });
    }
  };

  return FlowRunStore.of({
    saveRun: (run) => Effect.sync(() => void runs.set(run.runHash, run)),
    run: (runHash, now) => Effect.sync(() => live(runs.get(runHash), now)),
    partnerRunOf: (firstRunHash, now) =>
      Effect.sync(() =>
        Option.fromNullishOr(
          [...runs.values()]
            .filter((run) => run.firstRunHash === firstRunHash && run.expiresAt > now)
            .toSorted((a, b) => b.createdAt - a.createdAt)[0],
        ),
      ),
    deleteRun: (runHash) =>
      Effect.sync(() => {
        runs.delete(runHash);
        for (const [hash, link] of links) if (link.runHash === runHash) links.delete(hash);
      }),
    saveLink: (link) => Effect.sync(() => void links.set(link.tokenHash, link)),
    link: (tokenHash, now) => Effect.sync(() => live(links.get(tokenHash), now)),
    countSteps: (increments) =>
      Effect.sync(() =>
        add(stepCounts, increments, (increment) => ({
          version: increment.version,
          step: increment.step,
          event: increment.key as StepEvent,
          day: increment.day,
          count: 0,
        })),
      ),
    countOptions: (increments) =>
      Effect.sync(() =>
        add(optionCounts, increments, (increment) => ({
          version: increment.version,
          step: increment.step,
          option: increment.key,
          day: increment.day,
          count: 0,
        })),
      ),
    stepCounts: (flow, fromDay) =>
      Effect.sync(() =>
        [...stepCounts.entries()]
          .filter(([key, row]) => key.startsWith(`${flow}\u0000`) && row.day >= fromDay)
          .map(([, row]) => row),
      ),
    optionCounts: (flow, fromDay) =>
      Effect.sync(() =>
        [...optionCounts.entries()]
          .filter(([key, row]) => key.startsWith(`${flow}\u0000`) && row.day >= fromDay)
          .map(([, row]) => row),
      ),
    saveCheckout: (checkout) =>
      Effect.sync(() => void checkouts.set(checkout.referenceHash, checkout)),
    checkout: (referenceHash) =>
      Effect.sync(() => Option.fromNullishOr(checkouts.get(referenceHash))),
    checkoutsOfRun: (runHash) =>
      Effect.sync(() => [...checkouts.values()].filter((checkout) => checkout.runHash === runHash)),
    saveClaimCode: (code) =>
      Effect.sync(() => {
        for (const [hash, stored] of codes) {
          if (stored.referenceHash === code.referenceHash) codes.delete(hash);
        }
        codes.set(code.codeHash, code);
      }),
    claimCode: (codeHash, now) => Effect.sync(() => live(codes.get(codeHash), now)),
    deleteClaimCode: (codeHash) => Effect.sync(() => void codes.delete(codeHash)),
    purge: (now) =>
      Effect.sync(() => {
        for (const store of [runs, links, codes] as Array<Map<string, { expiresAt: number }>>) {
          for (const [key, value] of store) if (value.expiresAt <= now) store.delete(key);
        }
      }),
  });
};

export const InMemoryFlowRunStore = (): Layer.Layer<FlowRunStore> =>
  Layer.effect(FlowRunStore, Effect.sync(makeInMemoryFlowRunStore));
