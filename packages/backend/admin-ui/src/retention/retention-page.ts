import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, RetentionMode, pushHistory } from "../routes.ts";
import { ChartCard } from "../ui/chart.ts";
import { FilterBar, FilterSelect } from "../ui/filter-select.ts";
import { formatNumber } from "../ui/format.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { Segmented } from "../ui/table.ts";
import type { RetentionGrid, RetentionRow } from "@billet/contracts-admin-api/analytics";
import { GetRetention } from "./retention-api.ts";
import { cellView, highestShare, RETENTION_MODES, weekLabel } from "./retention-grid.ts";
import { pageTitle } from "../ui/page-title.ts";

const RetentionRoute = AdminRoute.subset(["Retention"]);

export const RetentionPageMessage = UiSchema.TaggedEnum({
  PickedMode: { mode: RetentionMode },
  PickedVariant: { value: Schema.String },
  PickedVersion: { value: Schema.String },
  ClickedRetry: {},
});

const RetentionPageDef = Html.component({
  name: "RetentionPage",
  props: Schema.Struct({ route: RetentionRoute }),
  model: Schema.Struct({}),
  message: RetentionPageMessage,
  queries: {
    grid: {
      query: GetRetention,
      args: ({ props }) => ({
        variant: props.route.search.variant,
        version: props.route.search.version,
      }),
    },
  },
});

const gridRow = RetentionPageDef.fragment(
  (h, row: RetentionRow, mode: RetentionMode, highest: number) =>
    h.tr
      .key(row.week)
      .class(row.week === "all" && "total")
      .children(
        h.th.attr("scope", "row").class("label").children(weekLabel(row.week)),
        h.td.class("label").children(row.pairs === null ? "too few" : formatNumber(row.pairs, 0)),
        row.cells[mode].map((cell, index) => {
          const view = cellView(cell, highest);
          return h.td
            .key(String(index))
            .class(...view.classes)
            .attr("title", view.title)
            .attr("aria-label", view.text === "" ? view.title : `${view.text}, ${view.title}`)
            .children(view.text);
        }),
      ),
);

const grid = RetentionPageDef.fragment((h, answer: RetentionGrid, mode: RetentionMode) => {
  const highest = highestShare(answer.rows, mode);
  const modeInfo = RETENTION_MODES.find((entry) => entry.mode === mode);
  return ChartCard(h, {
    title: modeInfo?.label ?? mode,
    description: modeInfo?.help,
    children: [
      h.div.class("heat-wrap").children(
        h.table.class("heat").children(
          h.caption
            .class("visually-hidden")
            .children(`Retention by week paired: ${modeInfo?.label ?? mode}`),
          h.thead.children(
            h.tr.children(
              h.th.attr("scope", "col").children("Week paired"),
              h.th.attr("scope", "col").children("Pairs"),
              answer.days.map((day) =>
                h.th.key(String(day)).attr("scope", "col").children(`Day ${day}`),
              ),
            ),
          ),
          h.tbody.children(answer.rows.map((row) => gridRow(h, row, mode, highest))),
        ),
      ),
      h.p
        .class("heat-legend")
        .children(
          h.span.children(
            h.i.class("key", "h4").attr("aria-hidden", "true"),
            "stronger colour is a higher share, within this view",
          ),
          h.span.children(
            h.i.class("key", "unreached").attr("aria-hidden", "true"),
            "not reached yet",
          ),
          h.span.children(
            h.i.class("key", "few").attr("aria-hidden", "true"),
            "under 5 pairs: too few",
          ),
          h.span.children(
            h.em.children("Italic"),
            " some pairs of the week are still too young; hover a cell for its count and 95% interval",
          ),
        ),
    ],
  });
});

export const RetentionPage = RetentionPageDef.make({
  init: () => ({}),
  update: {
    PickedMode: ($, { mode }) =>
      $.run(
        Router.patchSearch(AdminRoute, $.props.route, { mode }, pushHistory).pipe(Command.asNoop),
      ),
    PickedVariant: ($, { value }) =>
      $.run(
        Router.patchSearch(
          AdminRoute,
          $.props.route,
          {
            variant: value === "" ? undefined : value,
          },
          pushHistory,
        ).pipe(Command.asNoop),
      ),
    PickedVersion: ($, { value }) =>
      $.run(
        Router.patchSearch(
          AdminRoute,
          $.props.route,
          {
            version: value === "" ? undefined : value,
          },
          pushHistory,
        ).pipe(Command.asNoop),
      ),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h) => {
    const answer = h.queries.grid;
    const { mode, variant, version } = h.props.route.search;
    const options = AsyncResult.isSuccess(answer) ? answer.value.options : null;

    const filters = FilterBar(h).children(
      FilterSelect(h, {
        label: "Variant",
        value: variant ?? "",
        all: "All",
        options: (options?.variants ?? []).map((option) => ({
          value: `${option.key}=${option.variant}`,
          label: `${option.key}: ${option.variant}`,
        })),
        onPick: (value) => RetentionPageMessage.PickedVariant({ value }),
      }),
      FilterSelect(h, {
        label: "Build when paired",
        value: version ?? "",
        all: "All",
        options: (options?.appVersions ?? []).map((build) => ({
          value: build,
          label: build === "unknown" ? "unknown (no report)" : build,
        })),
        onPick: (value) => RetentionPageMessage.PickedVersion({ value }),
      }),
    );

    const body = () => {
      if (AsyncResult.isFailure(answer)) {
        return ErrorState(h, {
          status: failedStatus(answer),
          what: "retention",
          onRetry: RetentionPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(answer)) return LoadingBlock(h, "Loading retention", "chart");
      const anyPairs = answer.value.rows.some((row) => row.pairs !== null);
      if (!anyPairs) {
        const filtered = variant !== undefined || version !== undefined;
        return EmptyState(h, {
          icon: "chart",
          boxed: true,
          title: "Not enough pairs yet",
          body: `A row appears once 5 pairs formed in a week${filtered ? " under these filters." : "."}`,
        });
      }
      return grid(h, answer.value, mode);
    };

    return h.div.children(
      h.header.class("page-head").children(
        h.div.children(
          pageTitle(h).children("Retention"),
          h.p.children(
            "Pairs by the week they formed (UTC, from Monday), and the share retained N days " +
              "after. Day 0 is the day they paired.",
          ),
        ),
        h.div.class("actions").children(
          Segmented(h, {
            name: "mode",
            label: "What counts as retained",
            value: mode,
            segments: RETENTION_MODES.map((entry) => ({ value: entry.mode, label: entry.label })),
            onPick: (value) => RetentionPageMessage.PickedMode({ mode: value }),
          }),
        ),
      ),
      filters,
      body(),
    );
  },
});
