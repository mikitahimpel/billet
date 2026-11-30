import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { analyticsEnabled } from "@billet/contracts-http-api/status";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { Badge } from "../ui/badge.ts";
import { PageSection } from "../ui/section.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { SortHeader, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { GetStatus, StatusHistory } from "./status-api.ts";
import { StatusEditor } from "./status-editor.ts";
import { StatusColumn, statusRows, visibleStatusRows } from "./status-history.ts";
import { pageTitle } from "../ui/page-title.ts";

/** As many saves as the history lists. */
const HISTORY_LIMIT = 50;

export const MaintenancePageMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  ClickedColumn: { column: StatusColumn },
  ClickedRetry: {},
});

const MaintenancePageDef = Html.component({
  name: "MaintenancePage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({ query: Schema.String, column: StatusColumn, direction: SortDirection }),
  message: MaintenancePageMessage,
  queries: {
    status: { query: GetStatus, args: () => ({}) },
    history: { query: StatusHistory, args: () => ({ limit: HISTORY_LIMIT }) },
  },
});

const COLUMNS: ReadonlyArray<{
  readonly column: StatusColumn;
  readonly label: string;
  readonly numeric?: true;
}> = [
  { column: "at", label: "When" },
  { column: "version", label: "Version", numeric: true },
  { column: "by", label: "Who" },
];

export const MaintenancePage = MaintenancePageDef.make({
  init: () => ({ query: "", column: "at", direction: "descending" }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    ClickedColumn: ($, { column }) => {
      const flipped: SortDirection = $.model.direction === "ascending" ? "descending" : "ascending";
      const first: SortDirection = column === "by" ? "ascending" : "descending";
      return $.evolve({ column, direction: $.model.column === column ? flipped : first });
    },
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, model) => {
    const { status, history } = h.queries;
    const { now } = h.props;
    const retrying = h.isRunning(ReloadPanel);
    const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;

    const pills =
      AsyncResult.isSuccess(status) &&
      h.div
        .class("actions")
        .children(
          status.value.status.maintenance.active
            ? Badge(h, { tone: "bad", text: "maintenance on", dot: true })
            : Badge(h, { tone: "good", text: "normal", dot: true }),
          !analyticsEnabled(status.value.status) &&
            Badge(h, { tone: "warn", text: "analytics off", dot: true }),
        );

    const editor = AsyncResult.isFailure(status)
      ? ErrorState(h, {
          status: failedStatus(status),
          what: "the status",
          onRetry: MaintenancePageMessage.ClickedRetry(),
          retrying,
        })
      : AsyncResult.isSuccess(status)
        ? StatusEditor(h, { props: { stored: status.value, now, zone } })
        : LoadingBlock(h, "Loading the status");

    const all = AsyncResult.isSuccess(history) ? statusRows(history.value) : [];
    const rows = visibleStatusRows(all, model);
    const historyBody = AsyncResult.isFailure(history)
      ? ErrorState(h, {
          status: failedStatus(history),
          what: "the history",
          onRetry: MaintenancePageMessage.ClickedRetry(),
          retrying,
        })
      : !AsyncResult.isSuccess(history)
        ? LoadingBlock(h, "Loading the history")
        : all.length === 0
          ? EmptyState(h, {
              icon: "inbox",
              boxed: true,
              title: "No changes yet",
              body: "Every save is kept here with who made it.",
            })
          : h.div.children(
              h.div.class("toolbar").children(
                h.div.class("search").children(
                  h.input
                    .class("input")
                    .attr("type", "search")
                    .attr("aria-label", "Search changes")
                    .attr("placeholder", "Search changes")
                    .value(model.query)
                    .on("input", ({ value }) => MaintenancePageMessage.UpdatedQuery({ value })),
                ),
                h.span
                  .class("count")
                  .attr("aria-live", "polite")
                  .children(
                    rows.length === all.length
                      ? `${all.length} changes`
                      : `${rows.length} of ${all.length}`,
                  ),
              ),
              TableFrame(h).children(
                h.table.class("data").children(
                  h.caption.class("visually-hidden").children("Status changes, newest first"),
                  h.thead.children(
                    h.tr.children(
                      COLUMNS.map(({ column, label, numeric }) =>
                        SortHeader(h, {
                          label,
                          numeric: numeric === true,
                          sorted: model.column === column ? model.direction : null,
                          onClick: MaintenancePageMessage.ClickedColumn({ column }),
                        }).key(column),
                      ),
                      h.th.attr("scope", "col").children("Change"),
                    ),
                  ),
                  h.tbody.children(
                    rows.map((row) =>
                      h.tr
                        .key(String(row.version))
                        .children(
                          h.td.children(
                            h.time
                              .attr("datetime", new Date(row.at).toISOString())
                              .attr("title", exactTime(row.at))
                              .children(relativeTime(row.at, now)),
                          ),
                          h.td.class("num").children(`v${row.version}`),
                          h.td.children(row.by),
                          h.td.children(row.summary),
                        ),
                    ),
                  ),
                ),
                rows.length === 0 &&
                  EmptyState(h, {
                    icon: "search",
                    title: "Nothing matches",
                    body: "Try another word, or clear the search.",
                  }),
              ),
            );

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Maintenance"),
            h.p.children(
              "What every app is told: maintenance, the oldest build allowed to run, and a notice. Works while D1 is down.",
            ),
          ),
          pills,
        ),
      editor,
      PageSection(h, { title: "History", children: [historyBody] }),
    );
  },
});
