import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, pushHistory } from "../routes.ts";
import { FilterBar, FilterSelect } from "../ui/filter-select.ts";
import { dayLabel, formatInterval, formatNumber, formatPercent } from "../ui/format.ts";
import { ErrorState, failedStatus } from "../ui/states.ts";
import { SkeletonRows, TableFrame } from "../ui/table.ts";
import type { FeatureGroup, FeatureUsage, UsageCell } from "@billet/contracts-admin-api/analytics";
import { GetFeatures } from "./features-api.ts";
import { pageTitle } from "../ui/page-title.ts";

const FeaturesRoute = AdminRoute.subset(["Features"]);

/** `<progress>` takes whole steps; a thousandth is finer than a pixel at this width. */
const BAR_STEPS = 1000;

export const FeaturesPageMessage = UiSchema.TaggedEnum({
  PickedSplit: { value: Schema.String },
  ClickedRetry: {},
});

const FeaturesPageDef = Html.component({
  name: "FeaturesPage",
  props: Schema.Struct({ route: FeaturesRoute }),
  model: Schema.Struct({}),
  message: FeaturesPageMessage,
  queries: {
    usage: { query: GetFeatures, args: ({ props }) => ({ split: props.route.search.split }) },
  },
});

const groupLabel = (group: FeatureGroup | undefined) => group?.variant ?? "Every pair";
const activeText = (pairs: number | null) =>
  pairs === null ? "too few" : `${formatNumber(pairs, 0)} pairs`;

const usageCell = FeaturesPageDef.fragment(
  (h, key: string, usage: UsageCell["d7"], group: string, window: string) => {
    if (usage === null) return h.td.key(key).class("num", "faint").children("too few");
    return h.td
      .key(key)
      .class("num", "usage")
      .attr(
        "title",
        `${group}, ${window}: ${usage.count} of ${usage.of} pairs; 95% ${formatInterval(usage)}`,
      )
      .children(
        h.span.children(formatPercent(usage.share)),
        h.progress
          .class("bar")
          .attr("max", String(BAR_STEPS))
          .attr("value", String(Math.round(usage.share * BAR_STEPS)))
          .attr("aria-hidden", "true"),
      );
  },
);

const usageTable = FeaturesPageDef.fragment((h, usage: FeatureUsage) => {
  const areaLabel = new Map(usage.areas.map((area) => [area.area, area.label]));
  return TableFrame(h).children(
    h.table.class("data", "features").children(
      h.caption.class("visually-hidden").children("Share of active pairs using each feature"),
      h.thead.children(
        h.tr.children(
          h.th.attr("scope", "col").attr("rowspan", "2").children("Feature"),
          usage.groups.map((group, index) =>
            h.th
              .key(String(index))
              .attr("scope", "colgroup")
              .attr("colspan", "2")
              .class("group-head")
              .children(groupLabel(group)),
          ),
        ),
        h.tr.children(
          usage.groups.flatMap((group, index) => [
            h.th
              .key(`${index}-7`)
              .attr("scope", "col")
              .class("num")
              .children("7 days", h.span.class("cell-sub").children(activeText(group.active.d7))),
            h.th
              .key(`${index}-30`)
              .attr("scope", "col")
              .class("num")
              .children("30 days", h.span.class("cell-sub").children(activeText(group.active.d30))),
          ]),
        ),
      ),
      h.tbody.children(
        usage.rows.map((row) =>
          h.tr
            .key(`${row.area}:${row.event ?? "any"}`)
            .class(row.event === null && "area")
            .children(
              h.th
                .attr("scope", "row")
                .children(
                  row.event === null
                    ? h.b.children(`${areaLabel.get(row.area) ?? row.area}: any`)
                    : h.span.class("mono", "event").children(row.event),
                ),
              row.cells.flatMap((cell, index) => {
                const group = groupLabel(usage.groups[index]);
                return [
                  usageCell(h, `${index}-7`, cell.d7, group, "last 7 days"),
                  usageCell(h, `${index}-30`, cell.d30, group, "last 30 days"),
                ];
              }),
            ),
        ),
      ),
    ),
  );
});

export const FeaturesPage = FeaturesPageDef.make({
  init: () => ({}),
  update: {
    PickedSplit: ($, { value }) =>
      $.run(
        Router.patchSearch(
          AdminRoute,
          $.props.route,
          {
            split: value === "" ? undefined : value,
          },
          pushHistory,
        ).pipe(Command.asNoop),
      ),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h) => {
    const usage = h.queries.usage;
    const { split } = h.props.route.search;
    const lede = AsyncResult.isSuccess(usage)
      ? `Of the pairs active in each window (any event after pairing), the share that used each ` +
        `feature: the last 7 days from ${dayLabel(usage.value.from.d7)}, the last 30 from ` +
        `${dayLabel(usage.value.from.d30)}. Under 5 pairs: too few.`
      : "Of the pairs active in each window (any event after pairing), the share that used " +
        "each feature. Under 5 pairs: too few.";

    const body = () => {
      if (AsyncResult.isFailure(usage)) {
        return ErrorState(h, {
          status: failedStatus(usage),
          what: "feature usage",
          onRetry: FeaturesPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(usage)) {
        return TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading feature usage"),
              SkeletonRows(h, 3),
            ),
        );
      }
      return usageTable(h, usage.value);
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(h.div.children(pageTitle(h).children("Feature usage"), h.p.children(lede))),
      FilterBar(h).children(
        FilterSelect(h, {
          label: "Split by",
          value: split ?? "",
          all: "Nothing",
          options: (AsyncResult.isSuccess(usage) ? usage.value.experiments : []).map((key) => ({
            value: key,
            label: `Variant of ${key}`,
          })),
          onPick: (value) => FeaturesPageMessage.PickedSplit({ value }),
        }),
      ),
      body(),
    );
  },
});
