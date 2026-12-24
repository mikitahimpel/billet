import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, pushHistory } from "../routes.ts";
import { Dialog } from "../ui/dialog.ts";
import { FilterSelect } from "../ui/filter-select.ts";
import { Icon } from "../ui/icons.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { Segmented } from "../ui/table.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import {
  addStep,
  enteredText,
  funnelRows,
  groupTitle,
  MAX_STEPS,
  MIN_STEPS,
  RANGES,
  removeStep,
  replaceStep,
  stepsOf,
  UNITS,
  unitNoun,
  WINDOWS,
} from "./funnel-builder.ts";
import {
  deleteFunnel,
  FunnelsTag,
  GetFunnel,
  ListSavedFunnels,
  postFunnel,
  WriteOutcome,
} from "./funnels-api.ts";
import { pageTitle } from "../ui/page-title.ts";
import { AdminClient } from "../ui/admin-client.ts";
import {
  type FunnelGroup,
  type SavedFunnel,
  FunnelDefinition,
  FunnelRange,
  FunnelUnit,
  FunnelWindow,
} from "@billet/contracts-admin-api/funnel";

const FunnelsRoute = AdminRoute.subset(["Funnels"]);
type FunnelsRoute = typeof FunnelsRoute.Type;

/** The server refuses a longer name. */
const MAX_NAME = 80;
/** `<progress>` takes whole steps; a thousandth is finer than a pixel at this width. */
const BAR_STEPS = 1000;

const Doomed = Schema.Struct({ id: Schema.String, name: Schema.String });

export const FunnelsPageMessage = UiSchema.TaggedEnum({
  PickedStep: { index: Schema.Number, name: Schema.String },
  ClickedRemoveStep: { index: Schema.Number },
  ClickedAddStep: { steps: Schema.Array(Schema.String) },
  PickedWindow: { value: FunnelWindow },
  PickedUnit: { value: FunnelUnit },
  PickedRange: { value: FunnelRange },
  PickedSplit: { value: Schema.String },
  UpdatedName: { value: Schema.String },
  SubmittedSave: {},
  CompletedSave: { name: Schema.String, outcome: WriteOutcome },
  ClickedDelete: { funnel: Doomed },
  ClickedCancelDelete: {},
  ClickedConfirmDelete: {},
  CompletedDelete: { name: Schema.String, outcome: WriteOutcome },
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
  ClickedRetry: {},
});

export class SaveFunnel extends Command.Service<SaveFunnel>()("admin/SaveFunnel", {
  args: { name: Schema.String, definition: FunnelDefinition },
  success: FunnelsPageMessage,
  mode: "queue",
  invalidates: () => [FunnelsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* AdminClient;
      return ({ name, definition }) =>
        postFunnel(name, definition).pipe(
          Effect.provideService(AdminClient, client),
          Effect.map((outcome) => FunnelsPageMessage.CompletedSave({ name, outcome })),
        );
    }),
  );
}

export class DeleteFunnel extends Command.Service<DeleteFunnel>()("admin/DeleteFunnel", {
  args: { id: Schema.String, name: Schema.String },
  success: FunnelsPageMessage,
  mode: "queue",
  invalidates: () => [FunnelsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* AdminClient;
      return ({ id, name }) =>
        deleteFunnel(id).pipe(
          Effect.provideService(AdminClient, client),
          Effect.map((outcome) => FunnelsPageMessage.CompletedDelete({ name, outcome })),
        );
    }),
  );
}

const ToastTimer = Command.make("FunnelToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(FunnelsPageMessage.ExpiredToast({ id })),
);

const FunnelsPageDef = Html.component({
  name: "FunnelsPage",
  props: Schema.Struct({ route: FunnelsRoute }),
  model: Schema.Struct({
    name: Schema.String,
    deleting: Schema.NullOr(Doomed),
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: FunnelsPageMessage,
  queries: {
    saved: { query: ListSavedFunnels, args: () => ({}) },
    result: {
      query: GetFunnel,
      args: ({ props }) => {
        const { search } = props.route;
        return {
          steps: stepsOf(search.steps),
          window: search.window,
          unit: search.unit,
          range: search.range,
          split: search.split,
        };
      },
    },
  },
});

/** The funnel URL with some of its search changed; a saved funnel keeps the split shown. */
const funnelHref = (route: FunnelsRoute, patch: Partial<FunnelsRoute["search"]>) =>
  AdminRoute.print(AdminRoute.Funnels({ search: { ...route.search, ...patch } }));

const patch = (route: FunnelsRoute, search: Partial<FunnelsRoute["search"]>) =>
  Router.patchSearch(AdminRoute, route, search, pushHistory).pipe(Command.asNoop);

const withSteps = (route: FunnelsRoute, steps: ReadonlyArray<string>) =>
  patch(route, { steps: steps.join(",") });

const toastOf = (id: number, done: string, name: string, outcome: WriteOutcome): Toast =>
  outcome._tag === "Done"
    ? { id, tone: "good", title: `${done} "${name}"`, detail: "" }
    : { id, tone: "bad", title: `Couldn't change "${name}"`, detail: outcome.message };

const stepPicker = FunnelsPageDef.fragment(
  (h, steps: ReadonlyArray<string>, events: ReadonlyArray<string>) =>
    h.ol.class("step-list").children(
      steps.map((name, index) =>
        h.li.key(`${index}`).children(
          h.span
            .class("step-number")
            .attr("aria-hidden", "true")
            .children(String(index + 1)),
          h.select
            .class("select", "mono")
            .attr("aria-label", `Step ${index + 1}`)
            .value(name)
            .on("change", ({ value }) => FunnelsPageMessage.PickedStep({ index, name: value }))
            .children(
              events.map((event) =>
                h.option
                  .key(event)
                  .attr("value", event)
                  .disabled(event !== name && steps.includes(event))
                  .children(event),
              ),
            ),
          steps.length > MIN_STEPS &&
            h.button
              .attr("type", "button")
              .class("button", "ghost", "small", "icon-only")
              .attr("aria-label", `Remove step ${index + 1}`)
              .on("click", FunnelsPageMessage.ClickedRemoveStep({ index }))
              .children(Icon(h, "close")),
        ),
      ),
      steps.length < MAX_STEPS &&
        h.li.key("add").children(
          h.button
            .attr("type", "button")
            .class("button", "small")
            .on("click", FunnelsPageMessage.ClickedAddStep({ steps: addStep(steps, events) }))
            .children("Add a step"),
        ),
    ),
);

const savedList = FunnelsPageDef.fragment(
  (h, funnels: ReadonlyArray<SavedFunnel>, route: FunnelsRoute) =>
    funnels.length === 0
      ? h.p.class("faint").children("No saved funnels yet.")
      : h.ul.class("saved-funnels").children(
          funnels.map((funnel) =>
            h.li.key(funnel.id).children(
              h.a
                .attr(
                  "href",
                  funnelHref(route, {
                    steps: funnel.definition.steps.join(","),
                    window: funnel.definition.window,
                    unit: funnel.definition.unit,
                  }),
                )
                .attr(
                  "title",
                  `${funnel.definition.steps.join(" → ")} · saved by ${funnel.createdBy}`,
                )
                .children(funnel.name),
              h.button
                .attr("type", "button")
                .class("button", "ghost", "small", "icon-only")
                .attr("aria-label", `Delete ${funnel.name}`)
                .on(
                  "click",
                  FunnelsPageMessage.ClickedDelete({
                    funnel: { id: funnel.id, name: funnel.name },
                  }),
                )
                .children(Icon(h, "close")),
            ),
          ),
        ),
);

const groupCard = FunnelsPageDef.fragment((h, group: FunnelGroup, unit: string) =>
  h.section
    .key(group.variant ?? "")
    .class("card")
    .attr("aria-label", `Funnel, ${groupTitle(group)}`)
    .children(
      h.header
        .class("card-head")
        .children(
          h.div.children(h.h2.children(groupTitle(group)), h.p.children(enteredText(group, unit))),
        ),
      h.div.class("card-body").children(
        h.div.class("scroll-x").children(
          h.table.class("data", "compact", "funnel-table").children(
            h.thead.children(
              h.tr.children(
                h.th.attr("scope", "col").children("Step"),
                h.th.attr("scope", "col").class("bar-col").attr("aria-hidden", "true"),
                h.th.attr("scope", "col").class("num").children(unitNoun(unit)),
                h.th.attr("scope", "col").class("num").children("From step before"),
                h.th.attr("scope", "col").class("num").children("Median time"),
              ),
            ),
            h.tbody.children(
              funnelRows(group).map((row) =>
                h.tr.key(row.label).children(
                  h.th.attr("scope", "row").class("mono").children(row.label),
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
                  h.td.class("num").children(row.median),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
);

export const FunnelsPage = FunnelsPageDef.make({
  init: () => ({ name: "", deleting: null, toast: null, toastCount: 0 }),
  update: {
    PickedStep: ($, { index, name }) =>
      $.run(
        withSteps($.props.route, replaceStep(stepsOf($.props.route.search.steps), index, name)),
      ),
    ClickedRemoveStep: ($, { index }) =>
      $.run(withSteps($.props.route, removeStep(stepsOf($.props.route.search.steps), index))),
    ClickedAddStep: ($, { steps }) => $.run(withSteps($.props.route, steps)),
    PickedWindow: ($, { value }) => $.run(patch($.props.route, { window: value })),
    PickedUnit: ($, { value }) => $.run(patch($.props.route, { unit: value })),
    PickedRange: ($, { value }) => $.run(patch($.props.route, { range: value })),
    PickedSplit: ($, { value }) =>
      $.run(patch($.props.route, { split: value === "" ? undefined : value })),
    UpdatedName: ($, { value }) => $.evolve({ name: value }),
    SubmittedSave: ($) => {
      const name = $.model.name.trim();
      if (name === "") return $.model;
      const { search } = $.props.route;
      const definition = { steps: stepsOf(search.steps), window: search.window, unit: search.unit };
      return $.run(SaveFunnel.make({ name, definition }));
    },
    CompletedSave: ($, { name, outcome }) => {
      const id = $.model.toastCount + 1;
      return $.evolve({
        name: outcome._tag === "Done" ? "" : $.model.name,
        toastCount: id,
        toast: toastOf(id, "Saved", name, outcome),
      }).run(ToastTimer.make({ id }));
    },
    ClickedDelete: ($, { funnel }) => $.evolve({ deleting: funnel }),
    ClickedCancelDelete: ($) => $.evolve({ deleting: null }),
    ClickedConfirmDelete: ($) =>
      $.model.deleting === null ? $.model : $.run(DeleteFunnel.make($.model.deleting)),
    CompletedDelete: ($, { name, outcome }) => {
      const id = $.model.toastCount + 1;
      return $.evolve({
        deleting: null,
        toastCount: id,
        toast: toastOf(id, "Deleted", name, outcome),
      }).run(ToastTimer.make({ id }));
    },
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, model) => {
    const { route } = h.props;
    const { search } = route;
    const steps = stepsOf(search.steps);
    const saved = h.queries.saved;
    const result = h.queries.result;
    const saving = h.isRunning(SaveFunnel);
    const removing = h.isRunning(DeleteFunnel);
    const retrying = h.isRunning(ReloadPanel);

    if (AsyncResult.isFailure(saved)) {
      return h.div.children(
        h.header.class("page-head").children(h.div.children(pageTitle(h).children("Funnels"))),
        ErrorState(h, {
          status: failedStatus(saved),
          what: "the event list",
          onRetry: FunnelsPageMessage.ClickedRetry(),
          retrying,
        }),
      );
    }
    if (!AsyncResult.isSuccess(saved)) return LoadingBlock(h, "Loading funnels");

    const builder = h.section
      .class("card", "funnel-builder")
      .attr("aria-label", "Build a funnel")
      .children(
        h.div.class("card-body").children(
          h.div
            .class("builder-steps")
            .children(h.h2.children("Steps"), stepPicker(h, steps, saved.value.events)),
          h.div.class("builder-options").children(
            h.div.class("option").children(
              h.span.class("filter-label").children("Window"),
              Segmented(h, {
                name: "window",
                label: "Window",
                value: search.window,
                segments: WINDOWS,
                onPick: (value) => FunnelsPageMessage.PickedWindow({ value }),
              }),
            ),
            h.div.class("option").children(
              h.span.class("filter-label").children("Count"),
              Segmented(h, {
                name: "unit",
                label: "Count",
                value: search.unit,
                segments: UNITS,
                onPick: (value) => FunnelsPageMessage.PickedUnit({ value }),
              }),
            ),
            h.div.class("option").children(
              h.span.class("filter-label").children("Step 1 in the last"),
              Segmented(h, {
                name: "range",
                label: "Step 1 in the last",
                value: search.range,
                segments: RANGES,
                onPick: (value) => FunnelsPageMessage.PickedRange({ value }),
              }),
            ),
            FilterSelect(h, {
              label: "Split by",
              value: search.split ?? "",
              all: "Nothing",
              options: (AsyncResult.isSuccess(result) ? result.value.experiments : []).map(
                (key) => ({ value: key, label: key }),
              ),
              onPick: (value) => FunnelsPageMessage.PickedSplit({ value }),
            }),
            h.form
              .class("save-funnel")
              .on("submit", () => FunnelsPageMessage.SubmittedSave(), { preventDefault: true })
              .children(
                h.input
                  .class("input")
                  .attr("aria-label", "Name for this funnel")
                  .attr("placeholder", "Name this funnel")
                  .attr("maxlength", String(MAX_NAME))
                  .attr("required", "")
                  .value(model.name)
                  .on("input", ({ value }) => FunnelsPageMessage.UpdatedName({ value })),
                h.button
                  .attr("type", "submit")
                  .class("button")
                  .disabled(saving || model.name.trim() === "")
                  .children(
                    saving && h.span.class("spinner").attr("aria-hidden", "true"),
                    saving ? "Saving…" : "Save",
                  ),
              ),
          ),
        ),
      );

    const results = () => {
      if (AsyncResult.isFailure(result)) {
        return ErrorState(h, {
          status: failedStatus(result),
          what: "this funnel",
          onRetry: FunnelsPageMessage.ClickedRetry(),
          retrying,
        });
      }
      if (!AsyncResult.isSuccess(result)) return LoadingBlock(h, "Counting the funnel", "chart");
      if (result.value.groups.length === 0) {
        return EmptyState(h, { icon: "chart", boxed: true, title: "Nothing to count yet" });
      }
      return h.div
        .class("funnel-groups")
        .children(result.value.groups.map((group) => groupCard(h, group, search.unit)));
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Funnels"),
            h.p.children(
              "Pick 2 to 6 steps from the event list. Each step counts once it happens after the " +
                "one before, within the window of step 1. Times come from each day's first and " +
                "last moment, so a step is never placed earlier than it happened.",
            ),
          ),
        ),
      builder,
      PageSection(h, { title: "Saved", children: [savedList(h, saved.value.funnels, route)] }),
      PageSection(h, {
        title: "Result",
        description:
          search.split === undefined
            ? 'Groups under 5 show "too few".'
            : `Everyone, then each variant of ${search.split}. Groups under 5 show "too few".`,
        children: [results()],
      }),
      Dialog(h, {
        open: model.deleting !== null,
        title: `Delete "${model.deleting?.name ?? ""}"?`,
        description: "Only the saved definition goes; nothing else changes.",
        onCancel: FunnelsPageMessage.ClickedCancelDelete(),
        body: [],
        footer: [
          h.button
            .attr("type", "button")
            .class("button")
            .on("click", FunnelsPageMessage.ClickedCancelDelete())
            .children("Cancel"),
          h.button
            .attr("type", "button")
            .class("button", "danger")
            .disabled(removing)
            .on("click", FunnelsPageMessage.ClickedConfirmDelete())
            .children("Delete"),
        ],
      }),
      ToastRegion(h, { toast: model.toast, onDismiss: FunnelsPageMessage.ClickedDismissToast() }),
    );
  },
});
