import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";

/* Charts are inline SVG drawn with attributes and classes only: the Worker's CSP blocks inline
   styles, and the stylesheet gives every mark its colour, so light and dark come for free. */

const SPARK_WIDTH = 120;
const SPARK_HEIGHT = 32;
const CHART_WIDTH = 560;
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

/** A trend without axes, for a tile. `label` is what a screen reader hears instead. */
export const Sparkline = <M>(
  h: Html.H<M>,
  options: { readonly values: ReadonlyArray<number>; readonly label: string },
) => {
  const max = Math.max(...options.values, 0);
  const min = Math.min(...options.values, max);
  const box = { left: 0, top: 2, width: SPARK_WIDTH, height: SPARK_HEIGHT - 4 };
  const points = pointsOf(options.values, box, { min, max });
  const line = pathOf(points);
  const last = points.at(-1);
  const area =
    last === undefined ? "" : `${line} L${round(last.x)} ${SPARK_HEIGHT} L0 ${SPARK_HEIGHT} Z`;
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
    readonly delta?: { readonly text: string; readonly direction: Direction };
    readonly hint?: string;
    readonly chart?: View.Content<M>;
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

export interface Series {
  readonly name: string;
  /** `s1` is the current span in the accent, `s2` the span before as a dashed grey. */
  readonly tone: "s1" | "s2" | "s3";
  readonly values: ReadonlyArray<number>;
}

/** Lines over time on one axis, with gridlines at round values and hover titles per point. */
export const LineChart = <M>(
  h: Html.H<M>,
  options: {
    readonly label: string;
    readonly xLabels: ReadonlyArray<string>;
    readonly series: ReadonlyArray<Series>;
    readonly format?: (value: number) => string;
    /** The point under the pointer, owned by the caller's Model. */
    readonly hovered: number | null;
    readonly onHover: (index: number | null) => M;
  },
) => {
  const { hovered } = options;
  const format = options.format ?? ((value: number) => String(value));
  const highest = Math.max(0, ...options.series.flatMap((s) => s.values));
  const ticks = niceTicks(highest);
  const top = ticks.at(-1) ?? 1;
  const plot = {
    left: CHART_LEFT,
    top: CHART_TOP,
    width: CHART_WIDTH - CHART_LEFT - 4,
    height: CHART_HEIGHT - CHART_TOP - CHART_BOTTOM,
  };
  const y = (value: number) => plot.top + plot.height - (value / (top || 1)) * plot.height;
  const count = options.xLabels.length;
  const step = count > 1 ? plot.width / (count - 1) : 0;
  const labelEvery = Math.max(1, Math.ceil(count / 6));
  const primary = options.series[0];
  const primaryPoints =
    primary === undefined ? [] : pointsOf(primary.values, plot, { min: 0, max: top });
  const fill =
    primaryPoints.length === 0
      ? ""
      : `${pathOf(primaryPoints)} L${round(plot.left + plot.width)} ${round(plot.top + plot.height)}` +
        ` L${plot.left} ${round(plot.top + plot.height)} Z`;
  return h.svg
    .class("chart")
    .attrs({
      viewBox: `0 0 ${CHART_WIDTH} ${CHART_HEIGHT}`,
      role: "img",
      "aria-label": options.label,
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
            d: pathOf(pointsOf(series.values, plot, { min: 0, max: top })),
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
          options.series.map((series) =>
            h.circle
              .key(series.name)
              .class("dot", series.tone)
              .attrs({
                cx: String(round(plot.left + hovered * step)),
                cy: String(round(y(series.values[hovered] ?? 0))),
                r: "3.5",
              }),
          ),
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
    .on("mouseleave", () => options.onHover(null));
};

/** What the hovered point of a `LineChart` says, for the line above the chart. */
export const readoutOf = (
  options: {
    readonly xLabels: ReadonlyArray<string>;
    readonly series: ReadonlyArray<Series>;
    readonly format?: (value: number) => string;
  },
  hovered: number | null,
): string | null => {
  if (hovered === null) return null;
  const format = options.format ?? ((value: number) => String(value));
  const values = options.series.map((s) => `${s.name} ${format(s.values[hovered] ?? 0)}`);
  return [options.xLabels[hovered] ?? "", ...values].join(" · ");
};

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
    readonly description?: string;
    readonly legend?: ReadonlyArray<{ readonly name: string; readonly tone: Series["tone"] }>;
    readonly children: C;
  },
) =>
  h.section
    .class("card", "chart-card")
    .attr("aria-label", options.title)
    .children(
      h.header
        .class("card-head")
        .children(
          h.div.children(
            h.h2.children(options.title),
            options.description !== undefined && h.p.children(options.description),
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
