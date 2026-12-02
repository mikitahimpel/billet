import { flowStoreContract } from "./flow-store-contract.ts";
import { makeInMemoryFlowStore } from "./in-memory-flow-store.ts";

flowStoreContract("in-memory", () => Promise.resolve(makeInMemoryFlowStore()));
