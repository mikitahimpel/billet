import { Schema } from "effect";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";
import type { FlagItem } from "@billet/contracts-admin-api/experiments";
import { type FlagConfig } from "@billet/contracts-domain/flag-config";

export const KindFilter = Schema.Literals(["all", "flag", "experiment"]);
export type KindFilter = typeof KindFilter.Type;

export const FlagColumn = Schema.Literals([
  "key",
  "kind",
  "state",
  "serving",
  "exposure",
  "version",
  "changed",
]);
export type FlagColumn = typeof FlagColumn.Type;

export type StateTone = "good" | "bad" | "muted";

/** The one pill a flag shows: killed beats its status. */
export const stateOf = (
  config: FlagConfig,
): { readonly tone: StateTone; readonly text: string } => {
  if (config.killed) return { tone: "bad", text: "killed" };
  if (config.status === "running") return { tone: "good", text: "running" };
  return { tone: "muted", text: config.status };
};

/** Each variant's share of the weights, 0 to 1; all-zero weights give all-zero shares. */
export const splitShares = (
  weights: Readonly<Record<string, number>>,
): Readonly<Record<string, number>> => {
  const entries = Object.entries(weights).map(
    ([variant, weight]) => [variant, Math.max(0, weight)] as const,
  );
  const total = entries.reduce((sum, [, weight]) => sum + weight, 0);
  return Object.fromEntries(
    entries.map(([variant, weight]) => [variant, total === 0 ? 0 : weight / total]),
  );
};

const percent = (share: number) => `${Math.round(share * 100)}%`;

/** What a pair entering now gets: the default unless it runs with weight on several variants. */
export const servingText = (config: FlagConfig): string => {
  const live = Object.entries(splitShares(config.weights)).filter(([, share]) => share > 0);
  const [only] = live;
  if (config.killed || config.status !== "running" || only === undefined) return config.default;
  if (live.length === 1) return only[0];
  return live.map(([variant, share]) => `${variant} ${percent(share)}`).join(" · ");
};

const cellOf =
  (column: FlagColumn) =>
  (item: FlagItem): Cell => {
    switch (column) {
      case "key":
        return item.key;
      case "kind":
        return item.kind;
      case "state":
        return stateOf(item.config).text;
      case "serving":
        return servingText(item.config);
      case "exposure":
        return item.config.exposure;
      case "version":
        return item.version;
      case "changed":
        return item.updatedAt;
    }
  };

export interface FlagListView {
  readonly query: string;
  readonly kind: KindFilter;
  readonly column: FlagColumn;
  readonly direction: SortDirection;
}

export const visibleFlags = (
  items: ReadonlyArray<FlagItem>,
  view: FlagListView,
): ReadonlyArray<FlagItem> => {
  const shown = items.filter(
    (item) =>
      (view.kind === "all" || item.kind === view.kind) &&
      matchesQuery(
        `${item.key} ${item.kind} ${item.config.description} ${item.updatedBy ?? ""}`,
        view.query,
      ),
  );
  return sortRows(shown, cellOf(view.column), view.direction);
};
