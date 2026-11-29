import type { RetentionMode } from "../routes.ts";
import { heatLevel } from "../ui/chart.ts";
import { dayLabel, formatShare } from "../ui/format.ts";
import type { RetentionCell, RetentionRow } from "./retention-api.ts";

export const RETENTION_MODES: ReadonlyArray<{
  readonly mode: RetentionMode;
  readonly label: string;
  readonly help: string;
}> = [
  {
    mode: "both",
    label: "Both active",
    help: "Both partners opened the app or sent a note on day N.",
  },
  {
    mode: "either",
    label: "Either active",
    help: "At least one partner opened the app or sent a note on day N.",
  },
  {
    mode: "bothNote",
    label: "Both sent a note",
    help: "Both partners sent a note on day N: the north star at day 7.",
  },
];

/** The highest share in the view, which the strongest heat step stands for. */
export const highestShare = (rows: ReadonlyArray<RetentionRow>, mode: RetentionMode): number =>
  Math.max(
    0,
    ...rows.flatMap((row) =>
      row.cells[mode].flatMap((cell) => (cell.state === "value" ? [cell.share] : [])),
    ),
  );

export interface CellView {
  readonly text: string;
  readonly classes: ReadonlyArray<string>;
  readonly title: string;
}

/** What a cell shows, its colour step and its hover line. */
export const cellView = (cell: RetentionCell, highest: number): CellView => {
  switch (cell.state) {
    case "pending":
      return {
        text: "",
        classes: ["unreached"],
        title: "No pair of this week has reached this day yet",
      };
    case "too-few":
      return { text: "too few", classes: ["few"], title: "Fewer than 5 pairs: no number is shown" };
    case "value": {
      const interval = `${formatShare(cell.low, 0)}–${formatShare(cell.high, 0)}`;
      const young = cell.partial ? " · some pairs of this week are still too young" : "";
      return {
        text: formatShare(cell.share, 0),
        classes: [heatLevel(cell.share, highest), ...(cell.partial ? ["partial"] : [])],
        title: `${cell.count} of ${cell.of} pairs · 95% interval ${interval}${young}`,
      };
    }
  }
};

export const weekLabel = (week: string): string =>
  week === "all" ? "All weeks" : `${dayLabel(week)} week`;
