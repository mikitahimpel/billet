import { tiersContract } from "@billet/contracts-tiers/tiers-contract";
import type { ClientEventRule } from "./metrics.ts";

/**
 * The contracts' registration point for feature modules (docs/modules.md). A module's contracts
 * package depends on `effect` only and exports one `FeatureContract`; adding it to
 * `featureContracts` gives its events to `ClientEventName`, `clientEventRules` and the admin, and
 * its routes to the route pin test. Removing the line removes all of them.
 */

export interface FeatureRoute {
  readonly method: "GET" | "POST" | "PUT" | "DELETE";
  readonly path: `/v1/${string}`;
}

/** The rule the server checks, and the words the admin panel shows. */
export interface FeatureEvent {
  readonly rule: ClientEventRule;
  readonly label: string;
}

export interface FeatureContract {
  /** Kebab-case, the same as the module's flag key and its admin area. */
  readonly key: string;
  /** The admin area's name. */
  readonly label: string;
  readonly routes: Readonly<Record<string, FeatureRoute>>;
  /** Names start with the module's own prefix, so two modules never share one. */
  readonly events: Readonly<Record<string, FeatureEvent>>;
}

export const featureContracts = [tiersContract] as const satisfies ReadonlyArray<FeatureContract>;

/** The same list, read as plain contracts. */
export const registeredContracts: ReadonlyArray<FeatureContract> = featureContracts;

type EventNamesOf<Contract> = Contract extends { readonly events: infer Events }
  ? keyof Events & string
  : never;

/** Every module's event names, as one union. */
export type ModuleEventName = EventNamesOf<(typeof featureContracts)[number]>;

/** Fails at start-up on a name two modules share, or one that is already a core name. */
export const moduleEventsOf = (
  contracts: ReadonlyArray<FeatureContract>,
  coreNames: ReadonlyArray<string>,
): ReadonlyArray<readonly [string, FeatureEvent]> => {
  const entries = contracts.flatMap((contract) => Object.entries(contract.events));
  const names = new Set(coreNames);
  for (const [name] of entries) {
    if (names.has(name)) throw new Error(`the event ${name} is registered twice`);
    names.add(name);
  }
  return entries;
};

/** Fails at start-up on a route key or path two modules share. */
export const moduleRoutesOf = (
  contracts: ReadonlyArray<FeatureContract>,
): Readonly<Record<string, FeatureRoute>> => {
  const result: Record<string, FeatureRoute> = {};
  const paths = new Set<string>();
  for (const contract of contracts) {
    for (const [name, route] of Object.entries(contract.routes)) {
      const path = `${route.method} ${route.path}`;
      if (name in result || paths.has(path))
        throw new Error(`the route ${name} is registered twice`);
      result[name] = route;
      paths.add(path);
    }
  }
  return result;
};
