import { Schema } from "effect";
import { stateOf } from "../flags/flag-list.ts";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";
import type {
  ExperimentItem,
  ExperimentMetric,
  ExperimentResults as Results,
  Verdict,
} from "@billet/contracts-admin-api/experiments";
import type { ExperimentAction } from "./experiments-api.ts";

type MetricUnit = ExperimentMetric["unit"];
import { type FlagConfig } from "@billet/contracts-domain/flag-config";

export const StatusFilter = Schema.Literals(["all", "running", "stopped", "draft", "killed"]);
export type StatusFilter = typeof StatusFilter.Type;

export const ExperimentColumn = Schema.Literals([
  "key",
  "state",
  "exposure",
  "variants",
  "pairs",
  "result",
  "changed",
]);
export type ExperimentColumn = typeof ExperimentColumn.Type;

/** The buttons an experiment offers in its state: start or stop, then kill or unkill. */
export const actionsOf = (config: FlagConfig): ReadonlyArray<ExperimentAction> => {
  const startable = config.status === "draft" || config.status === "stopped";
  const stoppable = config.status === "running";
  return [
    ...(startable ? (["start"] as const) : []),
    ...(stoppable ? (["stop"] as const) : []),
    config.killed ? "unkill" : "kill",
  ];
};

export interface ActionCopy {
  readonly label: string;
  readonly done: string;
  readonly body: string;
  /** Primary for a start, danger for a kill, plain for the rest. */
  readonly tone: "primary" | "danger" | "plain";
}

export const ACTIONS: Readonly<Record<ExperimentAction, ActionCopy>> = {
  start: {
    label: "Start",
    done: "started",
    body: "New pairs start entering it at its exposure and split. Pairs already assigned keep their variant.",
    tone: "primary",
  },
  stop: {
    label: "Stop",
    done: "stopped",
    body: "No new pairs enter it. Pairs already in it keep their variant until you kill it.",
    tone: "plain",
  },
  kill: {
    label: "Kill",
    done: "killed",
    body: "Every pair gets the default variant right away, whatever they were assigned. You can unkill it later.",
    tone: "danger",
  },
  unkill: {
    label: "Unkill",
    done: "unkilled",
    body: "Pairs go back to their assigned variants.",
    tone: "plain",
  },
};

export const pairsIn = (item: ExperimentItem): number =>
  item.results === null ? 0 : item.results.variants.reduce((sum, v) => sum + v.pairs, 0);

export type VerdictSummary =
  | { readonly _tag: "NoPairs" }
  | { readonly _tag: "Ahead"; readonly leader: string }
  | { readonly _tag: "NoDifference" }
  | { readonly _tag: "NotEnough" };

/** The table's short form of the verdict. */
export const verdictSummary = (results: Results | null): VerdictSummary => {
  if (results === null) return { _tag: "NoPairs" };
  const { verdict } = results;
  if (verdict.kind === "ahead" && verdict.leader !== null) {
    return { _tag: "Ahead", leader: verdict.leader };
  }
  if (verdict.kind === "overlap" && !verdict.small) return { _tag: "NoDifference" };
  return { _tag: "NotEnough" };
};

/** "Title: the rest." as a banner's bold line and its body, the rest capitalised. */
export const verdictLines = (
  verdict: Verdict,
): { readonly title: string; readonly body: string } => {
  const at = verdict.text.indexOf(": ");
  if (at < 0) return { title: verdict.text, body: "" };
  const rest = verdict.text.slice(at + 2);
  return { title: verdict.text.slice(0, at), body: rest.charAt(0).toUpperCase() + rest.slice(1) };
};

/** A metric's value: a share as a percent, a per-day rate to two places. */
export const formatMetric = (unit: MetricUnit, value: number): string =>
  unit === "share" ? `${(value * 100).toFixed(1).replace(/\.0$/, "")}%` : value.toFixed(2);

/** A difference from the baseline: "+2.1 pts" for a share, "−0.40" for a rate. */
export const formatMetricDiff = (unit: MetricUnit, value: number): string => {
  const sign = value > 0 ? "+" : value < 0 ? "−" : "±";
  const size = Math.abs(value);
  return `${sign}${unit === "share" ? `${(size * 100).toFixed(1)} pts` : size.toFixed(2)}`;
};

const cellOf =
  (column: ExperimentColumn) =>
  (item: ExperimentItem): Cell => {
    switch (column) {
      case "key":
        return item.key;
      case "state":
        return stateOf(item.config).text;
      case "exposure":
        return item.config.exposure;
      case "variants":
        return item.variants.length;
      case "pairs":
        return pairsIn(item);
      case "result":
        return item.results?.verdict.kind ?? null;
      case "changed":
        return item.updatedAt;
    }
  };

export interface ExperimentListView {
  readonly query: string;
  readonly status: StatusFilter;
  readonly column: ExperimentColumn;
  readonly direction: SortDirection;
}

/** Only the registry's experiments; flags have their own page. */
export const experimentsOf = (items: ReadonlyArray<ExperimentItem>) =>
  items.filter((item) => item.kind === "experiment");

export const statusMatches = (item: ExperimentItem, status: StatusFilter): boolean =>
  status === "all" || stateOf(item.config).text === status;

export const visibleExperiments = (
  items: ReadonlyArray<ExperimentItem>,
  view: ExperimentListView,
): ReadonlyArray<ExperimentItem> => {
  const shown = items.filter(
    (item) =>
      statusMatches(item, view.status) &&
      matchesQuery(
        `${item.key} ${item.config.description} ${stateOf(item.config).text}`,
        view.query,
      ),
  );
  return sortRows(shown, cellOf(view.column), view.direction);
};

/** The forest plot's axis: tenths up to 40%, fifths above, never past 100%. */
export const forestAxis = (
  highest: number,
): { readonly top: number; readonly ticks: ReadonlyArray<number> } => {
  const floor = Math.max(0.1, highest);
  const step = floor <= 0.4 ? 0.1 : 0.2;
  const top = Math.min(1, Math.ceil(floor / step - 1e-9) * step);
  const count = Math.round(top / step);
  return {
    top,
    ticks: Array.from({ length: count + 1 }, (_, index) => Math.round(index * step * 100) / 100),
  };
};
