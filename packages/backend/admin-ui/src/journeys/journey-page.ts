import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { JourneyRange, type JourneyGroup } from "@billet/contracts-admin-api/journeys";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, pushHistory } from "../routes.ts";
import { FilterSelect } from "../ui/filter-select.ts";
import { Icon } from "../ui/icons.ts";
import { pageTitle } from "../ui/page-title.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { Segmented } from "../ui/table.ts";
import { GetJourneyReport, type JourneySource, ListJourneys } from "./journeys-api.ts";
import {
  breakdownOptions,
  defaultDraft,
  type DraftJson,
  draftJourneyOf,
  draftOf,
  enteredText,
  fileOf,
  groupTitle,
  howText,
  KEYS,
  ORDERS,
  RANGES,
  stepRows,
  unitNoun,
  WINDOWS,
  withNextStep,
  withoutStep,
  withStep,
} from "./journey-view.ts";
import { type Journey, maxSteps, minSteps } from "@billet/contracts-journeys/journey";

const JourneyRoutes = AdminRoute.subset(["Journey", "JourneyDraft"]);
type JourneyRoutes = typeof JourneyRoutes.Type;

/** `<progress>` takes whole steps; a thousandth is finer than a pixel at this width. */
const BAR_STEPS = 1000;

export const JourneyPageMessage = UiSchema.TaggedEnum({
  PickedRange: { value: JourneyRange },
  PickedBreakdown: { value: Schema.String },
  PickedStep: { index: Schema.Number, name: Schema.String },
  ClickedRemoveStep: { index: Schema.Number },
  ClickedAddStep: { events: Schema.Array(Schema.String) },
  PickedKey: { value: Schema.String },
  PickedOrder: { value: Schema.String },
  PickedWindow: { value: Schema.String },
  ClickedRetry: {},
});

const sourceOf = (route: JourneyRoutes): JourneySource =>
  route._tag === "Journey"
    ? { _tag: "Catalog", id: route.params.id }
    : { _tag: "Draft", journey: draftJourneyOf(route.search.journey) };

const JourneyPageDef = Html.component({
  name: "JourneyPage",
  props: Schema.Struct({ route: JourneyRoutes }),
  model: Schema.Struct({}),
  message: JourneyPageMessage,
  queries: {
    list: { query: ListJourneys, args: () => ({}) },
    report: {
      query: GetJourneyReport,
      args: ({ props }) => ({
        source: sourceOf(props.route),
        range: props.route.search.range,
        breakdown: props.route._tag === "Journey" ? props.route.search.breakdown : undefined,
      }),
    },
  },
});

const patchJourney = (
  route: JourneyRoutes,
  search: { range?: JourneyRange; breakdown?: string | undefined },
) =>
  route._tag === "Journey"
    ? Router.patchSearch(AdminRoute, route, search, pushHistory).pipe(Command.asNoop)
    : Router.patchSearch(AdminRoute, route, { range: search.range }, pushHistory).pipe(
        Command.asNoop,
      );

const draftJsonOf = (route: JourneyRoutes): DraftJson => {
  if (route._tag !== "JourneyDraft") return defaultDraft;
  const draft = draftOf(route.search.journey);
  return draft._tag === "Ok" ? draft.json : defaultDraft;
};

/** Writes an edited draft into the URL; only the draft page has one. */
const withDraft = (route: JourneyRoutes, edit: (draft: DraftJson) => DraftJson) =>
  Router.patchSearch(
    AdminRoute,
    route,
    { journey: JSON.stringify(edit(draftJsonOf(route))) },
    pushHistory,
  ).pipe(Command.asNoop);

const groupCard = JourneyPageDef.fragment((h, journey: Journey, group: JourneyGroup) =>
  h.section
    .key(group.value ?? "")
    .class("card")
    .attr("aria-label", `Journey, ${groupTitle(group)}`)
    .children(
      h.header
        .class("card-head")
        .children(
          h.div.children(
            h.h2.children(groupTitle(group)),
            h.p.children(enteredText(journey, group)),
          ),
        ),
      h.div.class("card-body").children(
        h.div.class("scroll-x").children(
          h.table.class("data", "compact", "funnel-table").children(
            h.thead.children(
              h.tr.children(
                h.th.attr("scope", "col").children("Step"),
                h.th.attr("scope", "col").class("bar-col").attr("aria-hidden", "true"),
                h.th.attr("scope", "col").class("num").children(unitNoun(journey)),
                h.th.attr("scope", "col").class("num").children("From step before"),
                h.th.attr("scope", "col").class("num").children("Median time"),
              ),
            ),
            h.tbody.children(
              stepRows(journey, group).map((row) =>
                h.tr
                  .key(row.label)
                  .class(!row.linked && "apart")
                  .children(
                    h.th.attr("scope", "row").children(
                      h.div.children(row.label),
                      h.div.class("faint", "mono", "step-events").children(row.events),
                      !row.linked && h.div.class("faint").children("Counted apart"),
                      row.surveys.map((note) =>
                        h.div.key(note).class("survey-note").children(Icon(h, "info"), note),
                      ),
                    ),
                    h.td
                      .class("bar-col")
                      .attr("aria-hidden", "true")
                      .children(
                        row.bar !== null &&
                          h.progress
                            .class("bar")
                            .attr("max", String(BAR_STEPS))
                            .attr("value", String(Math.round(row.bar * BAR_STEPS))),
                      ),
                    h.td.class("num", row.count === "too few" && "faint").children(row.count),
                    h.td
                      .class("num")
                      .attr("title", row.conversionTitle ?? undefined)
                      .children(row.conversion),
                    h.td
                      .class("num")
                      .attr("title", row.medianTitle ?? undefined)
                      .children(row.median),
                  ),
              ),
            ),
          ),
        ),
      ),
    ),
);

const draftEditor = JourneyPageDef.fragment((h, draft: DraftJson, events: ReadonlyArray<string>) =>
  h.section
    .class("card", "funnel-builder")
    .attr("aria-label", "Draft a journey")
    .children(
      h.div.class("card-body").children(
        h.div.class("builder-steps").children(
          h.h2.children("Steps"),
          h.ol.class("step-list").children(
            draft.steps.map((step, index) =>
              h.li.key(`${index}`).children(
                h.span
                  .class("step-number")
                  .attr("aria-hidden", "true")
                  .children(String(index + 1)),
                h.select
                  .class("select", "mono")
                  .attr("aria-label", `Step ${index + 1}`)
                  .value(step.events[0] ?? "")
                  .on("change", ({ value }) =>
                    JourneyPageMessage.PickedStep({ index, name: value }),
                  )
                  .children(
                    events.map((event) => h.option.key(event).attr("value", event).children(event)),
                  ),
                draft.steps.length > minSteps &&
                  h.button
                    .attr("type", "button")
                    .class("button", "ghost", "small", "icon-only")
                    .attr("aria-label", `Remove step ${index + 1}`)
                    .on("click", JourneyPageMessage.ClickedRemoveStep({ index }))
                    .children(Icon(h, "close")),
              ),
            ),
            draft.steps.length < maxSteps &&
              h.li
                .key("add")
                .children(
                  h.button
                    .attr("type", "button")
                    .class("button", "small")
                    .on("click", JourneyPageMessage.ClickedAddStep({ events }))
                    .children("Add a step"),
                ),
          ),
        ),
        h.div.class("builder-options").children(
          h.div.class("option").children(
            h.span.class("filter-label").children("Count"),
            Segmented(h, {
              name: "key",
              label: "Count",
              value: draft.key,
              segments: KEYS,
              onPick: (value) => JourneyPageMessage.PickedKey({ value }),
            }),
          ),
          h.div.class("option").children(
            h.span.class("filter-label").children("Order"),
            Segmented(h, {
              name: "order",
              label: "Order",
              value: draft.order,
              segments: ORDERS,
              onPick: (value) => JourneyPageMessage.PickedOrder({ value }),
            }),
          ),
          FilterSelect(h, {
            label: "Window",
            value: draft.window,
            options: WINDOWS.map((value) => ({ value, label: value })),
            onPick: (value) => JourneyPageMessage.PickedWindow({ value }),
          }),
          h.label
            .class("journey-file")
            .children(
              h.span
                .class("filter-label")
                .children("As a file in packages/contracts/journeys/journeys/"),
              h.textarea
                .class("input", "mono")
                .attr("readonly", "")
                .attr("rows", "8")
                .value(fileOf(draft)),
            ),
        ),
      ),
    ),
);

export const JourneyPage = JourneyPageDef.make({
  init: () => ({}),
  update: {
    PickedRange: ($, { value }) => $.run(patchJourney($.props.route, { range: value })),
    PickedBreakdown: ($, { value }) =>
      $.run(patchJourney($.props.route, { breakdown: value === "" ? undefined : value })),
    PickedStep: ($, { index, name }) =>
      $.props.route._tag === "JourneyDraft"
        ? $.run(withDraft($.props.route, (draft) => withStep(draft, index, name)))
        : $.model,
    ClickedRemoveStep: ($, { index }) =>
      $.props.route._tag === "JourneyDraft"
        ? $.run(withDraft($.props.route, (draft) => withoutStep(draft, index)))
        : $.model,
    ClickedAddStep: ($, { events }) =>
      $.props.route._tag === "JourneyDraft"
        ? $.run(withDraft($.props.route, (draft) => withNextStep(draft, events)))
        : $.model,
    PickedKey: ($, { value }) =>
      $.props.route._tag === "JourneyDraft"
        ? $.run(withDraft($.props.route, (draft) => ({ ...draft, key: value })))
        : $.model,
    PickedOrder: ($, { value }) =>
      $.props.route._tag === "JourneyDraft"
        ? $.run(withDraft($.props.route, (draft) => ({ ...draft, order: value })))
        : $.model,
    PickedWindow: ($, { value }) =>
      $.props.route._tag === "JourneyDraft"
        ? $.run(withDraft($.props.route, (draft) => ({ ...draft, window: value })))
        : $.model,
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h) => {
    const { route } = h.props;
    const report = h.queries.report;
    const list = h.queries.list;
    const retrying = h.isRunning(ReloadPanel);
    const draftState = route._tag === "JourneyDraft" ? draftOf(route.search.journey) : undefined;
    const known = AsyncResult.isSuccess(report) ? report.value.journey : undefined;
    const title = route._tag === "JourneyDraft" ? "Try a draft" : (known?.title ?? route.params.id);

    const controls = h.div.class("toolbar", "journey-controls").children(
      h.div.class("option").children(
        h.span.class("filter-label").children("Step 1 in the last"),
        Segmented(h, {
          name: "range",
          label: "Step 1 in the last",
          value: route.search.range,
          segments: RANGES,
          onPick: (value) => JourneyPageMessage.PickedRange({ value }),
        }),
      ),
      route._tag === "Journey" &&
        known !== undefined &&
        known.breakdowns.length > 0 &&
        FilterSelect(h, {
          label: "Break down by",
          value: route.search.breakdown ?? "",
          all: "Nothing",
          options: breakdownOptions(known),
          onPick: (value) => JourneyPageMessage.PickedBreakdown({ value }),
        }),
    );

    const results = () => {
      if (AsyncResult.isFailure(report)) {
        return ErrorState(h, {
          status: failedStatus(report),
          what:
            route._tag === "JourneyDraft"
              ? "this draft (the Worker may refuse it)"
              : "this journey",
          onRetry: JourneyPageMessage.ClickedRetry(),
          retrying,
        });
      }
      if (!AsyncResult.isSuccess(report)) return LoadingBlock(h, "Counting the journey", "chart");
      const value = report.value;
      if (value.groups.length === 0) {
        return EmptyState(h, { icon: "chart", boxed: true, title: "Nothing to count yet" });
      }
      return h.div.children(
        value.capped &&
          h.div
            .class("banner", "info")
            .children(
              Icon(h, "info"),
              h.div.children(
                "Some people did one thing more often than the query keeps, so a step may be " +
                  "placed later than it happened. Counts are never overstated.",
              ),
            ),
        h.div
          .class("funnel-groups")
          .children(value.groups.map((group) => groupCard(h, value.journey, group))),
      );
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children(title),
            h.p.children(
              known?.description ?? "",
              known !== undefined && ` ${howText(known)}`,
              known !== undefined && h.span.class("faint", "mono").children(` v${known.version}`),
            ),
          ),
        ),
      route._tag === "JourneyDraft" &&
        draftState?._tag === "Bad" &&
        h.div
          .class("banner", "bad")
          .children(
            Icon(h, "alert"),
            h.div.children(`${draftState.message} Showing the default draft.`),
          ),
      route._tag === "JourneyDraft" &&
        draftEditor(h, draftJsonOf(route), AsyncResult.isSuccess(list) ? list.value.events : []),
      controls,
      PageSection(h, {
        title: "Funnel",
        description:
          route._tag === "Journey" && route.search.breakdown !== undefined
            ? `Everyone, then each ${route.search.breakdown}. Groups under 5 show "too few".`
            : 'Groups under 5 show "too few". Hover a share for its 95% interval.',
        children: [results()],
      }),
    );
  },
});
