import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { StatGrid, StatTile } from "../ui/chart.ts";
import { formatNumber } from "../ui/format.ts";
import { RecordTable } from "../ui/record-table.ts";
import { column } from "../ui/records.ts";
import { PageSection } from "../ui/section.ts";
import { ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { onANote, reportRow } from "./report-rows.ts";
import { GetReports, REPORTS_LIMIT } from "./reports-api.ts";
import { pageTitle } from "../ui/page-title.ts";

export const ReportsPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const ReportsPageDef = Html.component({
  name: "ReportsPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({}),
  message: ReportsPageMessage,
  queries: { reports: { query: GetReports, args: () => ({}) } },
});

const COLUMNS = [
  column("Reason"),
  column("Reported"),
  column("Pair"),
  column("Note", { optional: true }),
  column("Details"),
  column("When"),
];
const WHEN_COLUMN = 5;

const pageHead = ReportsPageDef.fragment((h) =>
  h.header
    .class("page-head")
    .children(
      h.div.children(
        pageTitle(h).children("Reports"),
        h.p.children(
          "What users told the team about their partner, newest first. Act within a day: block or delete the reported account by hand, and reply to the reporter if they gave a way to.",
        ),
      ),
    ),
);

/** Partner reports. Read-only: acting on one happens outside the panel. */
export const ReportsPage = ReportsPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const { reports } = h.queries;
    if (AsyncResult.isFailure(reports)) {
      return h.div.children(
        pageHead(h),
        ErrorState(h, {
          status: failedStatus(reports),
          what: "the reports",
          onRetry: ReportsPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        }),
      );
    }
    if (!AsyncResult.isSuccess(reports)) {
      return h.div.children(pageHead(h), LoadingBlock(h, "Loading reports"));
    }
    const answer = reports.value;
    return h.div.children(
      pageHead(h),
      StatGrid(h)
        .class("fitted")
        .children(
          StatTile(h, { label: "Reports", value: formatNumber(answer.total), hint: "all time" }),
          StatTile(h, {
            label: "On a note",
            value: formatNumber(onANote(answer.reports)),
            hint: `of the newest ${REPORTS_LIMIT}`,
          }),
        ),
      PageSection(h, {
        title: "Reports",
        description:
          "The reported user, the pair and, when there is one, the note or photo it is about.",
        children: [
          RecordTable(h, {
            key: "reports",
            props: {
              caption: "Reports",
              noun: "reports",
              columns: COLUMNS,
              rows: answer.reports.map(reportRow),
              now: h.props.now,
              sortColumn: WHEN_COLUMN,
              sortDirection: "descending",
              placeholder: "Search reason, person, pair or details",
              filter: null,
              emptyTitle: "No reports",
              emptyBody: "A report sent from the app appears here at once.",
            },
          }),
        ],
      }),
    );
  },
});
