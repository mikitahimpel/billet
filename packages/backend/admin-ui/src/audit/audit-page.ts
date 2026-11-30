import { UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html, HtmlCommand, HtmlSubscription } from "@effect/ui/html";
import type { ExperimentKey } from "@billet/contracts-domain/flags";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { StatusHistory } from "../maintenance/status-api.ts";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { Icon } from "../ui/icons.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus } from "../ui/states.ts";
import { Segmented, SkeletonRows, SortHeader, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { ListAudit, STATUS_CHANGES_LIMIT } from "./audit-api.ts";
import {
  AreaFilter,
  areaMatches,
  AuditColumn,
  type AuditRow,
  mergeAudit,
  visibleAudit,
} from "./audit-list.ts";
import { pageTitle } from "../ui/page-title.ts";

export const AuditPageMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  PickedArea: { value: AreaFilter },
  ClickedColumn: { column: AuditColumn },
  PressedSlash: {},
  CompletedFocusSearch: {},
  ClickedClearFilters: {},
  ClickedRetry: {},
});

const SearchRef = Html.ref("AuditSearch", "input");

const COLUMNS: ReadonlyArray<{
  readonly column: AuditColumn | null;
  readonly label: string;
  readonly optional?: true;
}> = [
  { column: "at", label: "When" },
  { column: "by", label: "Who", optional: true },
  { column: "area", label: "Area", optional: true },
  { column: "subject", label: "What" },
  { column: null, label: "Change" },
];

const AREAS: ReadonlyArray<readonly [AreaFilter, string]> = [
  ["all", "All"],
  ["flag", "Flags"],
  ["pair", "Pair overrides"],
  ["maintenance", "Maintenance"],
];

const AuditPageDef = Html.component({
  name: "AuditPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({
    query: Schema.String,
    area: AreaFilter,
    column: AuditColumn,
    direction: SortDirection,
  }),
  message: AuditPageMessage,
  queries: {
    flags: { query: ListAudit, args: () => ({}) },
    statuses: { query: StatusHistory, args: () => ({ limit: STATUS_CHANGES_LIMIT }) },
  },
});

const hrefOf = (row: AuditRow) =>
  row.flagKey === null
    ? AdminRoute.print(AdminRoute.Maintenance())
    : AdminRoute.print(AdminRoute.Flag({ params: { key: row.flagKey as ExperimentKey } }));

const auditRow = AuditPageDef.fragment((h, row: AuditRow) =>
  h.tr
    .key(row.id)
    .class("linked")
    .children(
      h.td.children(
        h.time
          .attr("datetime", new Date(row.at).toISOString())
          .attr("title", exactTime(row.at))
          .children(relativeTime(row.at, h.props.now)),
      ),
      h.td.class("optional").children(row.by),
      h.td
        .class("optional")
        .children(Badge(h, { tone: "neutral", text: row.area }).class("outline")),
      h.td.children(h.a.class("row-link", "mono").attr("href", hrefOf(row)).children(row.subject)),
      h.td.children(
        row.area === "maintenance"
          ? h.span.children(row.detail)
          : h.span
              .class("audit-change")
              .children(
                Badge(h, { tone: "neutral", text: row.action }).class("outline"),
                row.pairId !== null && h.span.class("mono").children(`pair ${row.pairId}`),
                row.detail !== "" && h.span.class("muted").children(row.detail),
              ),
      ),
    ),
);

export const AuditPage = AuditPageDef.make({
  init: () => ({ query: "", area: "all", column: "at", direction: "descending" }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    PickedArea: ($, { value }) => $.evolve({ area: value }),
    ClickedColumn: ($, { column }) => {
      const first: SortDirection = column === "at" ? "descending" : "ascending";
      const flipped: SortDirection = $.model.direction === "ascending" ? "descending" : "ascending";
      return $.evolve({ column, direction: $.model.column === column ? flipped : first });
    },
    PressedSlash: ($) =>
      $.run(HtmlCommand.focus(SearchRef, () => AuditPageMessage.CompletedFocusSearch())),
    CompletedFocusSearch: ($) => $.model,
    ClickedClearFilters: ($) => $.evolve({ query: "", area: "all" }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  subscriptions: () => [
    HtmlSubscription.shortcuts([{ key: "/", message: AuditPageMessage.PressedSlash() }]),
  ],
  view: (h, model) => {
    const { flags, statuses } = h.queries;
    const loaded = AsyncResult.isSuccess(flags) && AsyncResult.isSuccess(statuses);
    const failed = AsyncResult.isFailure(flags) || AsyncResult.isFailure(statuses);
    const all =
      AsyncResult.isSuccess(flags) && AsyncResult.isSuccess(statuses)
        ? mergeAudit(flags.value, statuses.value)
        : [];
    const rows = visibleAudit(all, model);

    const head = h.thead.children(
      h.tr.children(
        COLUMNS.map(({ column, label, optional }) =>
          column === null
            ? h.th.key(label).attr("scope", "col").children(label)
            : SortHeader(h, {
                label,
                sorted: model.column === column ? model.direction : null,
                optional: optional === true,
                onClick: AuditPageMessage.ClickedColumn({ column }),
              }).key(column),
        ),
      ),
    );

    const toolbar = h.div.class("toolbar").children(
      h.div.class("search").children(
        Icon(h, "search"),
        Input(h, {
          props: { value: model.query },
          onUpdate: ({ value }) => AuditPageMessage.UpdatedQuery({ value }),
        })
          .ref(SearchRef)
          .class("input")
          .attr("type", "search")
          .attr("aria-label", "Search changes")
          .attr("aria-keyshortcuts", "/")
          .attr("placeholder", "Search person, flag, action or pair"),
        model.query === "" && h.kbd.attr("aria-hidden", "true").children("/"),
      ),
      Segmented(h, {
        name: "area",
        label: "Area",
        value: model.area,
        segments: AREAS.map(([value, label]) => ({
          value,
          label,
          count: loaded ? all.filter((row) => areaMatches(row, value)).length : undefined,
        })),
        onPick: (value) => AuditPageMessage.PickedArea({ value }),
      }),
      loaded &&
        h.span
          .class("count")
          .attr("aria-live", "polite")
          .children(
            rows.length === all.length
              ? `${all.length} changes`
              : `${rows.length} of ${all.length}`,
          ),
    );

    const body = () => {
      if (failed) {
        return ErrorState(h, {
          status: failedStatus(flags, statuses),
          what: "the audit log",
          onRetry: AuditPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!loaded) {
        return TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading changes"),
              head,
              SkeletonRows(h, COLUMNS.length),
            ),
        );
      }
      if (all.length === 0) {
        return EmptyState(h, {
          icon: "inbox",
          boxed: true,
          title: "Nothing changed yet",
          body: "Saves, starts, stops, kills, overrides and status changes are listed here.",
        });
      }
      return TableFrame(h).children(
        h.table
          .class("data", "audit-table")
          .children(
            h.caption.class("visually-hidden").children("All changes"),
            head,
            h.tbody.children(rows.map((row) => auditRow(h, row))),
          ),
        rows.length === 0 &&
          EmptyState(h, {
            icon: "search",
            title: "Nothing matches",
            body: "Try another word, or clear the search.",
            actions: [
              h.button
                .attr("type", "button")
                .class("button", "small")
                .on("click", AuditPageMessage.ClickedClearFilters())
                .children("Clear filters"),
            ],
          }),
      );
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Audit log"),
            h.p.children("Every change made in this panel, with the Access email that made it."),
          ),
        ),
      !failed && toolbar,
      body(),
    );
  },
});
