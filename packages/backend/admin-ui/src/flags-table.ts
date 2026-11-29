import type { FlagItem } from "./flags-api.ts";

export const SortColumn = ["key", "kind", "status", "exposure", "version", "updatedAt"] as const;
export type SortColumn = (typeof SortColumn)[number];

export interface FlagSort {
  readonly column: SortColumn;
  readonly descending: boolean;
}

const valueOf = (item: FlagItem, column: SortColumn): string | number => {
  switch (column) {
    case "key":
      return item.key;
    case "kind":
      return item.kind;
    case "status":
      return item.config.killed ? "killed" : item.config.status;
    case "exposure":
      return item.config.exposure;
    case "version":
      return item.version;
    case "updatedAt":
      return item.updatedAt ?? 0;
  }
};

export const visibleFlags = (
  items: ReadonlyArray<FlagItem>,
  query: string,
  sort: FlagSort,
): ReadonlyArray<FlagItem> => {
  const needle = query.trim().toLowerCase();
  const matching = items.filter(
    (item) =>
      needle === "" ||
      item.key.includes(needle) ||
      item.config.description.toLowerCase().includes(needle),
  );
  const direction = sort.descending ? -1 : 1;
  return [...matching].sort((a, b) => {
    const left = valueOf(a, sort.column);
    const right = valueOf(b, sort.column);
    return left < right ? -direction : left > right ? direction : 0;
  });
};
