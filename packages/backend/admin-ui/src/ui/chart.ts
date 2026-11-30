import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";

/* Charts are inline SVG drawn with attributes and classes only: the Worker's CSP blocks inline
   styles, and the stylesheet gives every mark its colour, so light and dark come for free. */

const SPARK_WIDTH = 120;
const SPARK_HEIGHT = 32;
const CHART_WIDTH = 560;
/** A chart that spans the page draws on a wider canvas, so its text stays the size of the rest. */
const WIDE_CHART_WIDTH = 1120;
const CHART_HEIGHT = 200;
const CHART_LEFT = 36;
const CHART_BOTTOM = 22;
const CHART_TOP = 8;
/** Gridlines a reader can still count at a glance. */
const TICK_TARGET = 4;
/** Shares at or above this fill the strongest heat step, so a grid of low numbers still shows. */
const HEAT_STEPS = 7;

export interface Point {
  readonly x: number;
  readonly y: number;
}

/** Values spread evenly over the width, scaled between `min` (bottom) and `max` (top). */
export const pointsOf = (
  values: ReadonlyArray<number>,
  box: {
    readonly left: number;
    readonly top: number;
    readonly width: number;
    readonly height: number;
  },
  range: { readonly min: number; readonly max: number },
): ReadonlyArray<Point> => {
  const span = range.max - range.min || 1;
  const step = values.length > 1 ? box.width / (values.length - 1) : 0;
  return values.map((value, index) => ({
    x: box.left + index * step,
    y: box.top + box.height - ((value - range.min) / span) * box.height,
  }));
};

const round = (value: number) => Math.round(value * 10) / 10;

export const pathOf = (points: ReadonlyArray<Point>): string =>
  points.map((p, index) => `${index === 0 ? "M" : "L"}${round(p.x)} ${round(p.y)}`).join(" ");

/** A line through the values that lifts the pen over each missing one, so "too few" is a gap. */
export const gappedPathOf = (
  values: ReadonlyArray<number | null>,
  box: Parameters<typeof pointsOf>[1],
  range: Parameters<typeof pointsOf>[2],
): string => {
  const points = pointsOf(
    values.map((value) => value ?? 0),
    box,
    range,
  );
  let pen = false;
  const parts: Array<string> = [];
  points.forEach((point, index) => {
    if (values[index] === null || values[index] === undefined) {
      pen = false;
      return;
    }
    parts.push(`${pen ? "L" : "M"}${round(point.x)} ${round(point.y)}`);
    pen = true;
  });
  return parts.join(" ");
};

const known = (values: ReadonlyArray<number | null>): ReadonlyArray<number> =>
  values.filter((value): value is number => value !== null);

/** 1, 2, 2.5 or 5 times a power of ten, so axis labels read as round numbers. */
export const niceTicks = (max: number, target = TICK_TARGET): ReadonlyArray<number> => {
  if (max <= 0) return [0];
  const rough = max / target;
  const power = 10 ** Math.floor(Math.log10(rough));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * power).find((s) => s >= rough) ?? power * 10;
  const count = Math.ceil(max / step);
  return Array.from({ length: count + 1 }, (_, index) => round(index * step * 1000) / 1000);
};

/** `h0` (faint) to `h6` (strong): a share's place between 0 and the view's highest share. */
export const heatLevel = (share: number, highest: number): string => {
  const ratio = highest <= 0 ? 0 : Math.min(1, Math.max(0, share / highest));
  return `h${Math.min(HEAT_STEPS - 1, Math.floor(ratio * HEAT_STEPS))}`;
};

/** A trend without axes, for a tile. `label` is what a screen reader hears instead. A missing
 * value breaks the line, and the area is drawn only under an unbroken series. */
export const Sparkline = <M>(
  h: Html.H<M>,
  options: { readonly values: ReadonlyArray<number | null>; readonly label: string },
) => {
  const values = known(options.values);
  const max = Math.max(...values, 0);
  const min = Math.min(...values, max);
  const box = { left: 0, top: 2, width: SPARK_WIDTH, height: SPARK_HEIGHT - 4 };
  const line = gappedPathOf(options.values, box, { min, max });
  const unbroken = values.length === options.values.length && values.length > 1;
  const area = unbroken ? `${line} L${SPARK_WIDTH} ${SPARK_HEIGHT} L0 ${SPARK_HEIGHT} Z` : "";
  return h.svg
    .class("sparkline")
    .attrs({
      viewBox: `0 0 ${SPARK_WIDTH} ${SPARK_HEIGHT}`,
      preserveAspectRatio: "none",
      role: "img",
      "aria-label": options.label,
    })
    .children(h.path.class("area").attr("d", area), h.path.class("line").attr("d", line));
};

/** A 95% interval on a 0–1 scale with its point estimate, for shares such as retention.
 * Positions are percentages of the width, so the dot stays round at any width. */
export const IntervalBar = <M>(
  h: Html.H<M>,
  options: {
    readonly low: number;
    readonly high: number;
    readonly point: number;
    readonly label: string;
  },
) => {
  const x = (share: number) => `${round(Math.min(1, Math.max(0, share)) * 100)}%`;
  return h.svg
    .class("interval")
    .attrs({ role: "img", "aria-label": options.label })
    .children(
      h.line.class("track").attrs({ x1: "0%", x2: "100%", y1: "16", y2: "16" }),
      h.line.class("range").attrs({ x1: x(options.low), x2: x(options.high), y1: "16", y2: "16" }),
      h.circle.class("point").attrs({ cx: x(options.point), cy: "16", r: "5" }),
    );
};

export type Direction = "up" | "down" | "flat";

/** One figure of a stat grid: label, value, its change against the span before, and a chart. */
export const StatTile = <M>(
  h: Html.H<M>,
  options: {
    readonly label: string;
    readonly value: string;
    readonly delta?: { readonly text: string; readonly direction: Direction } | undefined;
    readonly hint?: string | undefined;
    readonly chart?: View.Content<M> | undefined;
  },
) =>
  h.div
    .class("stat")
    .children(
      h.span.class("stat-label").children(options.label),
      h.span
        .class("stat-value")
        .children(
          options.value,
          options.delta !== undefined &&
            h.span.class("delta", options.delta.direction).children(options.delta.text),
        ),
      options.hint !== undefined && h.span.class("stat-hint").children(options.hint),
      options.chart,
    );

export const StatGrid = <M>(h: Html.H<M>) => h.div.class("stat-grid");

/** Every `every`th label counted back from the last, so the newest day is always named and no
 * two labels crowd each other. */
const showsLabel = (index: number, count: number, every: number) =>
  (count - 1 - index) % every === 0;

/** `s1` is the current span in the accent, `s2` the span before as a dashed grey, `s3` a second
 * line. `c1`–`c8` are the groups of a split, and `other` the groups folded together. */
export type SeriesTone = "s1" | "s2" | "s3" | `c${1 | 2 | 3 | 4 | 5 | 6 | 7 | 8}` | "other";

/** How many groups a split can colour apart before the rest share `other`. */
export const SPLIT_TONES = 8;

/** A split's colour follows the group's place in a sorted list of names, not its rank, so a
 * build keeps its colour as others come and go. */
export const splitTone = (index: number): SeriesTone =>
  `c${((index % SPLIT_TONES) + 1) as 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8}`;

export interface Series {
  readonly name: string;
  readonly tone: SeriesTone;
  /** One value per x label; null is a gap, such as a point resting on too few pairs. */
  readonly values: ReadonlyArray<number | null>;
}

const KEY_STEPS: Readonly<Record<string, "back" | "forward" | "first" | "last">> = {
  ArrowLeft: "back",
  ArrowRight: "forward",
  Home: "first",
  End: "last",
};

/** Where the arrow keys move the reading point: from the newest point when nothing is read. */
export const steppedIndex = (key: string, hovered: number | null, count: number): number | null => {
  const step = KEY_STEPS[key];
  if (step === undefined || count === 0) return null;
  const last = count - 1;
  const from = hovered ?? last;
  switch (step) {
    case "back":
      return hovered === null ? last : Math.max(0, from - 1);
    case "forward":
      return hovered === null ? last : Math.min(last, from + 1);
    case "first":
      return 0;
    case "last":
      return last;
  }
};

/** Lines over time on one axis, with gridlines at round values. The pointer or the arrow keys
 * (once the chart has focus) pick a point, which the caller reads out with `readoutOf`. */
export const LineChart = <M>(
  h: Html.H<M>,
  options: {
    readonly label: string;
    readonly xLabels: ReadonlyArray<string>;
    readonly series: ReadonlyArray<Series>;
    readonly format?: (value: number) => string;
    /** Fills the area under the first series, for a single trend. */
    readonly fill?: boolean;
    /** The chart spans the page rather than half of it. */
    readonly wide?: boolean;
    /** The point under the pointer, owned by the caller's Model. */
    readonly hovered: number | null;
    readonly onHover: (index: number | null) => M;
  },
) => {
  const { hovered } = options;
  const chartWidth = options.wide === true ? WIDE_CHART_WIDTH : CHART_WIDTH;
  const format = options.format ?? ((value: number) => String(value));
  const highest = Math.max(0, ...options.series.flatMap((s) => known(s.values)));
  const ticks = niceTicks(highest);
  const top = ticks.at(-1) ?? 1;
  const plot = {
    left: CHART_LEFT,
    top: CHART_TOP,
    width: chartWidth - CHART_LEFT - 4,
    height: CHART_HEIGHT - CHART_TOP - CHART_BOTTOM,
  };
  const y = (value: number) => plot.top + plot.height - (value / (top || 1)) * plot.height;
  const count = options.xLabels.length;
  const step = count > 1 ? plot.width / (count - 1) : 0;
  const labelEvery = Math.max(1, Math.ceil(count / (options.wide === true ? 12 : 6)));
  const primary = options.series[0];
  const unbroken = primary !== undefined && known(primary.values).length === primary.values.length;
  const fill =
    options.fill !== true || !unbroken || primary === undefined || count < 2
      ? ""
      : `${gappedPathOf(primary.values, plot, { min: 0, max: top })}` +
        ` L${round(plot.left + plot.width)} ${round(plot.top + plot.height)}` +
        ` L${plot.left} ${round(plot.top + plot.height)} Z`;
  return h.svg
    .class("chart", options.wide === true && "wide")
    .attrs({
      viewBox: `0 0 ${chartWidth} ${CHART_HEIGHT}`,
      role: "img",
      tabindex: "0",
      "aria-label": `${options.label}. Left and right arrow keys read each point.`,
    })
    .children(
      h.g.class("grid").children(
        ticks.map((tick) =>
          h.line.key(String(tick)).attrs({
            x1: String(plot.left),
            x2: String(plot.left + plot.width),
            y1: String(round(y(tick))),
            y2: String(round(y(tick))),
          }),
        ),
      ),
      h.g.class("axis").children(
        ticks.map((tick) =>
          h.svgText
            .key(`y${tick}`)
            .attrs({
              x: String(plot.left - 8),
              y: String(round(y(tick)) + 4),
              "text-anchor": "end",
            })
            .children(format(tick)),
        ),
        options.xLabels.map(
          (text, index) =>
            showsLabel(index, count, labelEvery) &&
            h.svgText
              .key(`x${index}`)
              .attrs({
                x: String(round(plot.left + index * step)),
                y: String(CHART_HEIGHT - 4),
                "text-anchor": index === 0 ? "start" : index === count - 1 ? "end" : "middle",
              })
              .children(text),
        ),
      ),
      h.path.class("fill").attr("d", fill),
      [...options.series].reverse().map((series) =>
        h.path
          .key(series.name)
          .class("series", series.tone)
          .attrs({
            d: gappedPathOf(series.values, plot, { min: 0, max: top }),
            "vector-effect": "non-scaling-stroke",
          }),
      ),
      hovered !== null &&
        h.g.class("cursor").children(
          h.line.attrs({
            x1: String(round(plot.left + hovered * step)),
            x2: String(round(plot.left + hovered * step)),
            y1: String(plot.top),
            y2: String(plot.top + plot.height),
          }),
          options.series.map((series) => {
            const value = series.values[hovered];
            return (
              value !== null &&
              value !== undefined &&
              h.circle
                .key(series.name)
                .class("dot", series.tone)
                .attrs({
                  cx: String(round(plot.left + hovered * step)),
                  cy: String(round(y(value))),
                  r: "3.5",
                })
            );
          }),
        ),
      h.g.children(
        options.xLabels.map((_, index) =>
          h.rect
            .key(`hit${index}`)
            .class("hit")
            .attrs({
              x: String(round(plot.left + index * step - step / 2)),
              y: String(plot.top),
              width: String(round(Math.max(step, 1))),
              height: String(plot.height),
            })
            .on("mouseenter", () => options.onHover(index)),
        ),
      ),
    )
    .on("mouseleave", () => options.onHover(null))
    .on("blur", () => options.onHover(null))
    .on(
      "keydown",
      ({ key }) => {
        const next = steppedIndex(key, hovered, count);
        return next === null ? undefined : options.onHover(next);
      },
      { preventDefault: true },
    );
};

/** What the hovered point of a `LineChart` says, for the line above the chart. A missing value
 * reads as `missing`, "too few" where the server left it out. */
export const readoutOf = (
  options: {
    readonly xLabels: ReadonlyArray<string>;
    readonly series: ReadonlyArray<Series>;
    readonly format?: (value: number) => string;
    readonly missing?: string;
  },
  hovered: number | null,
): string | null => {
  if (hovered === null) return null;
  const format = options.format ?? ((value: number) => String(value));
  const values = options.series.map((s) => {
    const value = s.values[hovered];
    return `${s.name} ${value === null || value === undefined ? (options.missing ?? "—") : format(value)}`;
  });
  return [options.xLabels[hovered] ?? "", ...values].join(" · ");
};

/** Every value of a chart as a table, folded away under the chart for whoever wants the
 * numbers, a screen reader included. */
export const ChartTable = <M>(
  h: Html.H<M>,
  options: {
    readonly caption: string;
    readonly summary?: string;
    readonly xTitle: string;
    readonly xLabels: ReadonlyArray<string>;
    readonly columns: ReadonlyArray<{
      readonly name: string;
      readonly values: ReadonlyArray<string>;
    }>;
  },
) =>
  h.details.class("chart-table").children(
    h.summary.children(options.summary ?? "Show as table"),
    h.div.class("table-wrap").children(
      h.table.class("data", "compact").children(
        h.caption.class("visually-hidden").children(options.caption),
        h.thead.children(
          h.tr.children(
            h.th.attr("scope", "col").children(options.xTitle),
            options.columns.map((column) =>
              h.th.key(column.name).attr("scope", "col").class("num").children(column.name),
            ),
          ),
        ),
        h.tbody.children(
          options.xLabels.map((label, index) =>
            h.tr.key(`${index}`).children(
              h.th.attr("scope", "row").children(label),
              options.columns.map((column) =>
                h.td
                  .key(column.name)
                  .class("num")
                  .children(column.values[index] ?? "—"),
              ),
            ),
          ),
        ),
      ),
    ),
  );

export interface BarRow {
  readonly label: string;
  /** 0 to 1 of the longest bar; null for a step that shows "too few" or isn't counted. */
  readonly share: number | null;
  readonly value: string;
  readonly note?: string;
}

/** Bar resolution: `<progress>` takes whole steps, and a thousandth is finer than a pixel. */
const BAR_STEPS = 1000;

/** Horizontal bars with the figure at the end, for a funnel's steps or a feature's usage. Each
 * bar is a native `<progress>`, so its length needs no inline style and a reader hears it. */
export const BarList = <M>(
  h: Html.H<M>,
  options: { readonly label: string; readonly rows: ReadonlyArray<BarRow> },
) =>
  h.ol
    .class("bars")
    .attr("aria-label", options.label)
    .children(
      options.rows.map((row) =>
        h.li.key(row.label).children(
          h.span
            .class("bar-label")
            .children(
              h.span.children(row.label),
              row.note !== undefined && h.span.class("bar-note").children(row.note),
            ),
          h.progress
            .class("bar", row.share === null && "none")
            .attr("max", String(BAR_STEPS))
            .attr("value", String(Math.round((row.share ?? 0) * BAR_STEPS)))
            .attr("aria-label", `${row.label}: ${row.value}`),
          h.span.class("bar-value").children(row.value),
        ),
      ),
    );

/** Shares of one whole as one bar, such as a flag's split between its variants. */
export const SplitBar = <M>(
  h: Html.H<M>,
  options: { readonly label: string; readonly shares: ReadonlyArray<number> },
) => {
  const total = options.shares.reduce((sum, share) => sum + share, 0);
  const starts = options.shares.map((_, index) =>
    options.shares.slice(0, index).reduce((sum, share) => sum + share, 0),
  );
  return h.svg
    .class("split")
    .attrs({
      viewBox: "0 0 100 8",
      preserveAspectRatio: "none",
      role: "img",
      "aria-label": options.label,
    })
    .children(
      total === 0
        ? h.rect.class("empty").attrs({ x: "0", y: "0", width: "100", height: "8" })
        : options.shares.map((share, index) =>
            h.rect
              .key(String(index))
              .class("part", `p${index % 4}`)
              .attrs({
                x: String(round((starts[index] ?? 0) * 100)),
                y: "0",
                width: String(round(share * 100)),
                height: "8",
              }),
          ),
    );
};

/** A card around a chart: title, a line on what it counts, and a legend. */
export const ChartCard = <M, C extends View.Children<M>>(
  h: Html.H<M>,
  options: {
    readonly title: string;
    readonly description?: string | undefined;
    readonly legend?: ReadonlyArray<{ readonly name: string; readonly tone: Series["tone"] }>;
    readonly children: C;
  },
) =>
  h.section
    .class("card", "chart-card")
    .attr("aria-label", options.title)
    .children(
      h.header.class("card-head").children(
        h.div.children(
          h.h2.children(options.title),
          // Pages put the point under the pointer here, so a screen reader hears it.
          options.description !== undefined &&
            h.p.attr("aria-live", "polite").children(options.description),
        ),
      ),
      h.div
        .class("card-body")
        .children(
          options.legend !== undefined &&
            h.div
              .class("legend")
              .children(
                options.legend.map((item) =>
                  h.span
                    .key(item.name)
                    .children(h.i.class(item.tone).attr("aria-hidden", "true"), item.name),
                ),
              ),
          options.children,
        ),
    );
