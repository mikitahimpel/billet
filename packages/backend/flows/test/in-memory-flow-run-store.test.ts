import { flowRunStoreContract } from "./flow-run-store-contract.ts";
import { makeInMemoryFlowRunStore } from "./in-memory-flow-run-store.ts";

flowRunStoreContract("in-memory", () => Promise.resolve(makeInMemoryFlowRunStore()));
