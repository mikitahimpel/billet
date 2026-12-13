import { UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html, HtmlCommand, HtmlSubscription } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { AdminRoute } from "../routes.ts";
import { Badge, type Tone } from "../ui/badge.ts";
import { Icon } from "../ui/icons.ts";
import { SortDirection } from "../ui/sort.ts";
import { EmptyState, ErrorState, failedStatus } from "../ui/states.ts";
import { Segmented, SkeletonRows, SortHeader, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import {
  FlagColumn,
  KindFilter,
  servingText,
  stateOf,
  type StateTone,
  visibleFlags,
} from "./flag-list.ts";
import type { FlagItem } from "@billet/contracts-admin-api/experiments";
import { ListFlags, ReloadPanel } from "./flags-api.ts";
import { pageTitle } from "../ui/page-title.ts";

export const FlagsPageMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  PickedKind: { value: KindFilter },
  ClickedColumn: { column: FlagColumn },
  PressedSlash: {},
  CompletedFocusSearch: {},
  ClickedClearFilters: {},
  ClickedRetry: {},
});

const SearchRef = Html.ref("FlagSearch", "input");

const COLUMNS: ReadonlyArray<{
  readonly column: FlagColumn;
  readonly label: string;
  readonly numeric?: true;
  readonly optional?: true;
}> = [
  { column: "key", label: "Key" },
  { column: "kind", label: "Kind", optional: true },
  { column: "state", label: "State" },
  { column: "serving", label: "Serving", optional: true },
  { column: "exposure", label: "Exposure", numeric: true, optional: true },
  { column: "version", label: "Version", numeric: true, optional: true },
  { column: "changed", label: "Changed", optional: true },
];

const KINDS: ReadonlyArray<readonly [KindFilter, string]> = [
  ["all", "All"],
  ["flag", "Flags"],
  ["experiment", "Experiments"],
];

export const toneOf = (tone: StateTone): Tone => (tone === "muted" ? "neutral" : tone);

const FlagsPageDef = Html.component({
  name: "FlagsPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({
    query: Schema.String,
    kind: KindFilter,
    column: FlagColumn,
    direction: SortDirection,
  }),
  message: FlagsPageMessage,
  queries: { flags: { query: ListFlags, args: () => ({}) } },
});

const flagRow = FlagsPageDef.fragment((h, item: FlagItem) => {
  const state = stateOf(item.config);
  const edited = item.version !== 0 && item.updatedAt !== null;
  return h.tr
    .key(item.key)
    .class("linked")
    .children(
      h.td.children(
        h.a
          .class("row-link", "mono")
          .attr("href", AdminRoute.print(AdminRoute.Flag({ params: { key: item.key } })))
          .children(item.key),
        item.config.description !== "" &&
          h.span
            .class("cell-sub")
            .attr("title", item.config.description)
            .children(item.config.description),
      ),
      h.td.class("optional", "muted").children(item.kind === "flag" ? "Flag" : "Experiment"),
      h.td.children(
        Badge(h, {
          tone: toneOf(state.tone),
          text: state.text,
          dot: state.tone !== "muted",
        }),
      ),
      h.td.class("optional").children(
        h.span.class("serving", "mono").children(
          servingText(item.config)
            .split(" · ")
            .map((part) => h.span.key(part).children(part)),
        ),
      ),
      h.td.class("num", "optional").children(`${item.config.exposure}%`),
      h.td
        .class("num", "optional", "muted")
        .children(item.version === 0 ? "—" : `v${item.version}`),
      h.td
        .class("optional")
        .children(
          edited && item.updatedAt !== null
            ? h.span.children(
                h.span
                  .attr("title", exactTime(item.updatedAt))
                  .children(relativeTime(item.updatedAt, h.props.now)),
                h.span.class("cell-sub").children(item.updatedBy ?? ""),
              )
            : h.span.class("faint").children("Never edited"),
        ),
    );
});

export const FlagsPage = FlagsPageDef.make({
  init: () => ({ query: "", kind: "all", column: "key", direction: "ascending" }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    PickedKind: ($, { value }) => $.evolve({ kind: value }),
    ClickedColumn: ($, { column }) =>
      $.evolve({
        column,
        direction:
          $.model.column === column && $.model.direction === "ascending"
            ? "descending"
            : "ascending",
      }),
    PressedSlash: ($) =>
      $.run(HtmlCommand.focus(SearchRef, () => FlagsPageMessage.CompletedFocusSearch())),
    CompletedFocusSearch: ($) => $.model,
    ClickedClearFilters: ($) => $.evolve({ query: "", kind: "all" }),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  subscriptions: () => [
    HtmlSubscription.shortcuts([{ key: "/", message: FlagsPageMessage.PressedSlash() }]),
  ],
  view: (h, model) => {
    const flags = h.queries.flags;
    const items = AsyncResult.isSuccess(flags) ? flags.value : [];
    const rows = visibleFlags(items, model);
    const countOf = (kind: KindFilter) =>
      kind === "all" ? items.length : items.filter((item) => item.kind === kind).length;

    const head = h.thead.children(
      h.tr.children(
        COLUMNS.map(({ column, label, numeric, optional }) =>
          SortHeader(h, {
            label,
            sorted: model.column === column ? model.direction : null,
            numeric: numeric === true,
            optional: optional === true,
            onClick: FlagsPageMessage.ClickedColumn({ column }),
          }).key(column),
        ),
      ),
    );

    const toolbar = h.div.class("toolbar").children(
      h.div.class("search").children(
        Icon(h, "search"),
        Input(h, {
          props: { value: model.query },
          onUpdate: ({ value }) => FlagsPageMessage.UpdatedQuery({ value }),
        })
          .ref(SearchRef)
          .class("input")
          .attr("type", "search")
          .attr("aria-label", "Search flags")
          .attr("aria-keyshortcuts", "/")
          .attr("placeholder", "Search key, description or person"),
        model.query === "" && h.kbd.attr("aria-hidden", "true").children("/"),
      ),
      Segmented(h, {
        name: "kind",
        label: "Kind",
        value: model.kind,
        segments: KINDS.map(([value, label]) => ({
          value,
          label,
          count: AsyncResult.isSuccess(flags) ? countOf(value) : undefined,
        })),
        onPick: (value) => FlagsPageMessage.PickedKind({ value }),
      }),
      AsyncResult.isSuccess(flags) &&
        h.span
          .class("count")
          .attr("aria-live", "polite")
          .children(
            rows.length === items.length
              ? `${items.length} entries`
              : `${rows.length} of ${items.length}`,
          ),
    );

    const body = () => {
      if (AsyncResult.isFailure(flags)) {
        return ErrorState(h, {
          status: failedStatus(flags),
          what: "the flags",
          onRetry: FlagsPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(flags)) {
        return TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading flags"),
              head,
              SkeletonRows(h, COLUMNS.length),
            ),
        );
      }
      if (items.length === 0) {
        return EmptyState(h, {
          icon: "flag",
          boxed: true,
          title: "No flags yet",
          body: "Flags and experiments appear here once the backend's registry declares them.",
        });
      }
      return TableFrame(h).children(
        h.table
          .class("data")
          .children(
            h.caption.class("visually-hidden").children("Flags and experiments"),
            head,
            h.tbody.children(rows.map((item) => flagRow(h, item))),
          ),
        rows.length === 0 &&
          EmptyState(h, {
            icon: "search",
            title: "No matches",
            body:
              model.query === ""
                ? "Nothing of this kind."
                : `Nothing matches “${model.query.trim()}”.`,
            actions: [
              h.button
                .attr("type", "button")
                .class("button", "small")
                .on("click", FlagsPageMessage.ClickedClearFilters())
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
            pageTitle(h).children("Flags"),
            h.p.children(
              "Every experiment and remote flag the code declares, with its live configuration.",
            ),
          ),
        ),
      !AsyncResult.isFailure(flags) && toolbar,
      body(),
    );
  },
});
