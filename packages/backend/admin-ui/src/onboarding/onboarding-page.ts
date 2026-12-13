import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { BarList, StatGrid, StatTile } from "../ui/chart.ts";
import { formatNumber, formatPercent } from "../ui/format.ts";
import { RecordTable } from "../ui/record-table.ts";
import { column } from "../ui/records.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import type { OnboardingStepStats } from "@billet/contracts-admin-api/operations";
import { GetOnboarding } from "./onboarding-api.ts";
import {
  anyPicked,
  hasPicks,
  onboardingSummary,
  pickBars,
  retiredRow,
  stepCounts,
  stepRow,
} from "./onboarding-rows.ts";
import { pageTitle } from "../ui/page-title.ts";

export const OnboardingPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const OnboardingPageDef = Html.component({
  name: "OnboardingPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({}),
  message: OnboardingPageMessage,
  queries: { onboarding: { query: GetOnboarding, args: () => ({}) } },
});

const STEP_COLUMNS = [
  column("Step"),
  column("Question"),
  column("Kind", { optional: true }),
  column("Answered", { numeric: true }),
  column("Skipped", { numeric: true }),
  column("Skip rate", { numeric: true }),
];

const RETIRED_COLUMNS = [column("Step"), column("Answers", { numeric: true })];

const pageHead = OnboardingPageDef.fragment((h) =>
  h.header
    .class("page-head")
    .children(
      h.div.children(
        pageTitle(h).children("Onboarding"),
        h.p.children(
          "How each onboarding step was answered or skipped. Typed answers (names) are never shown here.",
        ),
      ),
    ),
);

const picksSection = OnboardingPageDef.fragment((h, step: OnboardingStepStats) =>
  PageSection(h, {
    title: step.title,
    description: stepCounts(step),
    children: [
      anyPicked(step)
        ? h.div
            .class("card", "card-body")
            .children(BarList(h, { label: step.title, rows: pickBars(step) }))
        : EmptyState(h, { icon: "inbox", boxed: true, title: "No picks yet" }),
    ],
  }).key(step.id),
);

/** Answer counts and skip rates per step. Read-only. */
export const OnboardingPage = OnboardingPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const { onboarding } = h.queries;
    if (AsyncResult.isFailure(onboarding)) {
      return h.div.children(
        pageHead(h),
        ErrorState(h, {
          status: failedStatus(onboarding),
          what: "the onboarding answers",
          onRetry: OnboardingPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        }),
      );
    }
    if (!AsyncResult.isSuccess(onboarding)) {
      return h.div.children(
        pageHead(h),
        h.div
          .class("stack")
          .children(LoadingBlock(h, "Loading steps"), LoadingBlock(h, "Loading answers")),
      );
    }
    const answer = onboarding.value;
    const summary = onboardingSummary(answer);
    return h.div.children(
      pageHead(h),
      StatGrid(h)
        .class("fitted")
        .children(
          StatTile(h, {
            label: "Accounts",
            value: formatNumber(answer.accounts),
            hint: "with an answer or a skip",
          }),
          StatTile(h, {
            label: "Skip rate",
            value: summary.skipRate === null ? "—" : formatPercent(summary.skipRate),
            hint: "all steps",
          }),
          StatTile(h, { label: "Questions", value: answer.version, hint: "version served" }),
        ),
      PageSection(h, {
        title: "Steps",
        description: "Served questions in order, then the steps the app draws itself.",
        children: [
          RecordTable(h, {
            key: "steps",
            props: {
              caption: "Steps",
              noun: "steps",
              columns: STEP_COLUMNS,
              rows: answer.steps.map(stepRow),
              now: h.props.now,
              sortColumn: null,
              sortDirection: "ascending",
              placeholder: "Search step or question",
              filter: null,
              emptyTitle: "No steps",
              emptyBody: null,
            },
          }),
        ],
      }),
      answer.steps.filter(hasPicks).map((step) => picksSection(h, step)),
      answer.retired.length > 0 &&
        PageSection(h, {
          title: "Retired steps",
          description: "Answers to steps the questions no longer have.",
          children: [
            RecordTable(h, {
              key: "retired",
              props: {
                caption: "Retired steps",
                noun: "steps",
                columns: RETIRED_COLUMNS,
                rows: answer.retired.map(retiredRow),
                now: h.props.now,
                sortColumn: null,
                sortDirection: "ascending",
                placeholder: "Search step",
                filter: null,
                emptyTitle: "No retired steps",
                emptyBody: null,
              },
            }),
          ],
        }),
    );
  },
});
