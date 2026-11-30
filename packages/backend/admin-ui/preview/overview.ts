// A sample Overview on made-up numbers, to judge the chart pieces before the real page is ported.
// The stand-in server builds it (scripts/stand-in.mjs); the embedded panel never includes it.
import { UiSchema } from "@effect/ui";
import { BrowserHost, Html } from "@effect/ui/html";
import { Effect, Layer, Schema } from "effect";
import { Banner } from "../src/ui/field.ts";
import {
  BarList,
  ChartCard,
  heatLevel,
  IntervalBar,
  LineChart,
  readoutOf,
  type Series,
  Sparkline,
  StatGrid,
  StatTile,
} from "../src/ui/chart.ts";
import { Shell } from "../src/ui/shell.ts";
import { Segmented } from "../src/ui/table.ts";
import "../src/styles.css";

const Range = Schema.Literals(["7", "30", "90"]);
type Range = typeof Range.Type;

const Message = UiSchema.TaggedEnum({
  PickedRange: { value: Range },
  HoveredActive: { index: Schema.NullOr(Schema.Number) },
  HoveredNotes: { index: Schema.NullOr(Schema.Number) },
  Ignored: {},
});

/** Deterministic noise, so every screenshot shows the same sample. */
const noise = (seed: number) => {
  let state = seed;
  return () => {
    state = (state * 1_103_515_245 + 12_345) % 2_147_483_648;
    return state / 2_147_483_648;
  };
};

const seriesOf = (days: number, start: number, growth: number, seed: number) => {
  const next = noise(seed);
  return Array.from({ length: days }, (_, day) => {
    const weekly = day % 7 === 5 || day % 7 === 6 ? 0.88 : 1;
    return Math.round((start + growth * day) * weekly * (0.94 + next() * 0.12));
  });
};

const dayLabels = (days: number) =>
  Array.from({ length: days }, (_, index) => {
    const date = new Date(Date.UTC(2026, 10, 29) - (days - 1 - index) * 86_400_000);
    return `${["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][date.getUTCMonth()]} ${date.getUTCDate()}`;
  });

const RETENTION_DAYS = [1, 3, 7, 14, 30, 60] as const;
const WEEKS = [
  "Sep 21",
  "Sep 28",
  "Oct 5",
  "Oct 12",
  "Oct 19",
  "Oct 26",
  "Nov 2",
  "Nov 9",
  "Nov 16",
  "Nov 23",
];
/** Week w has had (9 - w) * 7 + some days; a day it hasn't reached is null. */
const retention = WEEKS.map((_, week) => {
  const next = noise(week + 7);
  const age = (WEEKS.length - week) * 7 - 3;
  return RETENTION_DAYS.map((day, column) =>
    day > age ? null : Math.max(0.08, 0.78 - column * 0.11 - next() * 0.06),
  );
});

const OverviewDef = Html.component({
  name: "SampleOverview",
  props: Schema.Struct({}),
  model: Schema.Struct({
    range: Range,
    hoveredActive: Schema.NullOr(Schema.Number),
    hoveredNotes: Schema.NullOr(Schema.Number),
  }),
  message: Message,
});

const percent = (share: number) => `${Math.round(share * 100)}%`;

const Overview = OverviewDef.make({
  init: () => ({ range: "30", hoveredActive: null, hoveredNotes: null }),
  update: {
    PickedRange: ($, { value }) =>
      $.evolve({ range: value, hoveredActive: null, hoveredNotes: null }),
    HoveredActive: ($, { index }) => $.evolve({ hoveredActive: index }),
    HoveredNotes: ($, { index }) => $.evolve({ hoveredNotes: index }),
    Ignored: ($) => $.model,
  },
  view: (h, model) => {
    const days = Number(model.range);
    const labels = dayLabels(days);
    const active: ReadonlyArray<Series> = [
      { name: "Active people", tone: "s1", values: seriesOf(days, 340, 2.4, 3) },
      { name: "Span before", tone: "s2", values: seriesOf(days, 300, 1.6, 11) },
    ];
    const notes: ReadonlyArray<Series> = [
      { name: "Notes", tone: "s1", values: seriesOf(days, 1_100, 9, 5) },
      { name: "Span before", tone: "s2", values: seriesOf(days, 980, 6, 13) },
    ];
    const highest = Math.max(...retention.flat().filter((share) => share !== null));
    const activeChart = { xLabels: labels, series: active };
    const notesChart = { xLabels: labels, series: notes };

    const heat = h.table.class("heat").children(
      h.caption.class("visually-hidden").children("Both partners active, by week formed"),
      h.thead.children(
        h.tr.children(
          h.th.attr("scope", "col").children("Week formed"),
          h.th.attr("scope", "col").children("Pairs"),
          RETENTION_DAYS.map((day) =>
            h.th.key(String(day)).attr("scope", "col").children(`Day ${day}`),
          ),
        ),
      ),
      h.tbody.children(
        WEEKS.map((week, row) =>
          h.tr.key(week).children(
            h.td.class("label").children(week),
            h.td.class("label").children(String(18 + row * 3)),
            (retention[row] ?? []).map((share, column) =>
              share === null
                ? h.td.key(String(column)).class("unreached").attr("aria-label", "Not reached yet")
                : row === 0 && column === 5
                  ? h.td.key(String(column)).class("few").children("too few")
                  : h.td
                      .key(String(column))
                      .class(heatLevel(share, highest), row >= 7 && column >= 2 && "partial")
                      .attr("title", `${percent(share)} of ${18 + row * 3} pairs`)
                      .children(percent(share)),
            ),
          ),
        ),
      ),
    );

    return Shell(h, {
      current: "overview",
      ported: { flags: "/admin/next/" },
      environment: "dev",
      email: "owner@example.com",
      loadedAt: "Loaded 14:32 UTC",
      crumbs: [{ label: "Overview" }],
      navOpen: false,
      reloading: false,
      onOpenNav: Message.Ignored(),
      onCloseNav: Message.Ignored(),
      onReload: Message.Ignored(),
      onSkipToContent: Message.Ignored(),
      children: [
        h.header.class("page-head").children(
          h.div.children(
            h.h1.children("Overview"),
            h.p.children(`The last ${days} days against the ${days} before them.`),
          ),
          h.div.class("actions").children(
            Segmented(h, {
              name: "range",
              label: "Range",
              value: model.range,
              segments: [
                { value: "7", label: "7 days" },
                { value: "30", label: "30 days" },
                { value: "90", label: "90 days" },
              ],
              onPick: (value) => Message.PickedRange({ value }),
            }),
          ),
        ),
        h.div.class("stack").children(
          Banner(h, {
            tone: "info",
            children: [
              h.p.children(
                "Sample data. Every number on this page is made up, to judge the chart style; the page is not part of the panel.",
              ),
            ],
          }),
          StatGrid(h).children(
            StatTile(h, {
              label: "Daily active",
              value: "412",
              delta: { text: "+8.1%", direction: "up" },
              hint: "Mean per day",
              chart: Sparkline(h, {
                values: active[0]?.values ?? [],
                label: "Daily active, rising",
              }),
            }),
            StatTile(h, {
              label: "Weekly active",
              value: "1,284",
              delta: { text: "+3.4%", direction: "up" },
              hint: "On the last day",
              chart: Sparkline(h, { values: seriesOf(days, 1_150, 4, 21), label: "Weekly active" }),
            }),
            StatTile(h, {
              label: "New pairs",
              value: "96",
              delta: { text: "−4.0%", direction: "down" },
              hint: "Formed in the range",
              chart: Sparkline(h, {
                values: seriesOf(days, 30, 0.1, 8),
                label: "New pairs per day",
              }),
            }),
            StatTile(h, {
              label: "Notes per pair per day",
              value: "3.4",
              delta: { text: "±0.0", direction: "flat" },
              hint: "Over the days each pair existed",
              chart: Sparkline(h, { values: seriesOf(days, 34, 0, 4), label: "Notes per pair" }),
            }),
            StatTile(h, {
              label: "Pair completion",
              value: "61%",
              delta: { text: "+2 pts", direction: "up" },
              hint: "95% interval 55–67%",
              chart: IntervalBar(h, {
                low: 0.55,
                high: 0.67,
                point: 0.61,
                label: "61%, 55 to 67%",
              }),
            }),
            StatTile(h, {
              label: "D1 retention",
              value: "72%",
              delta: { text: "+1 pt", direction: "up" },
              hint: "95% interval 66–77%",
              chart: IntervalBar(h, {
                low: 0.66,
                high: 0.77,
                point: 0.72,
                label: "72%, 66 to 77%",
              }),
            }),
            StatTile(h, {
              label: "D7 retention",
              value: "48%",
              delta: { text: "−3 pts", direction: "down" },
              hint: "95% interval 41–55%",
              chart: IntervalBar(h, {
                low: 0.41,
                high: 0.55,
                point: 0.48,
                label: "48%, 41 to 55%",
              }),
            }),
            StatTile(h, {
              label: "Installed",
              value: "—",
              hint: "Counted by App Store Connect",
            }),
          ),
          h.div.class("chart-row").children(
            ChartCard(h, {
              title: "Active people",
              description:
                readoutOf(activeChart, model.hoveredActive) ??
                "Opened the app or sent a note, per UTC day.",
              legend: active.map(({ name, tone }) => ({ name, tone })),
              children: [
                LineChart(h, {
                  label: "Active people per day, this span and the span before",
                  ...activeChart,
                  hovered: model.hoveredActive,
                  onHover: (index) => Message.HoveredActive({ index }),
                }),
              ],
            }),
            ChartCard(h, {
              title: "Notes",
              description: readoutOf(notesChart, model.hoveredNotes) ?? "Notes sent per UTC day.",
              legend: notes.map(({ name, tone }) => ({ name, tone })),
              children: [
                LineChart(h, {
                  label: "Notes per day, this span and the span before",
                  ...notesChart,
                  hovered: model.hoveredNotes,
                  onHover: (index) => Message.HoveredNotes({ index }),
                }),
              ],
            }),
          ),
          ChartCard(h, {
            title: "Funnel",
            description: "All time, each step's conversion from the one before.",
            children: [
              BarList(h, {
                label: "Funnel from signed in to second day",
                rows: [
                  { label: "Installed", share: null, value: "—", note: "App Store Connect" },
                  { label: "Signed in", share: 1, value: "2,410" },
                  { label: "Paired", share: 0.71, value: "1,712", note: "71% of signed in" },
                  { label: "First note", share: 0.62, value: "1,494", note: "87% of paired" },
                  { label: "Second day", share: 0.47, value: "1,133", note: "76% of first note" },
                ],
              }),
            ],
          }),
          ChartCard(h, {
            title: "Retention",
            description:
              "Both partners active on day N, by the week the pair formed. Hatched: not reached; italics: only some pairs have reached it.",
            children: [h.div.class("heat-wrap").children(heat)],
          }),
        ),
      ],
    });
  },
});

const root = document.getElementById("app");
if (root === null) throw new Error("overview.html has no #app");

Layer.launch(BrowserHost.mount(Overview, Effect.succeed({}), root)).pipe(Effect.runFork);
