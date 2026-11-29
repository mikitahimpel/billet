import { UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { SortDirection } from "../ui/sort.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { AdminRoute } from "../routes.ts";
import { FlagColumn, KindFilter, servingText, stateOf, visibleFlags } from "./flag-list.ts";
import { type FlagItem, ListFlags } from "./flags-api.ts";

export const FlagsPageMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  PickedKind: { value: KindFilter },
  ClickedColumn: { column: FlagColumn },
});

const COLUMNS: ReadonlyArray<{
  readonly column: FlagColumn;
  readonly label: string;
  readonly num?: true;
}> = [
  { column: "key", label: "Key" },
  { column: "kind", label: "Kind" },
  { column: "state", label: "State" },
  { column: "serving", label: "Serving" },
  { column: "exposure", label: "Exposure", num: true },
  { column: "version", label: "Version", num: true },
  { column: "changed", label: "Changed" },
];

const KINDS: ReadonlyArray<readonly [KindFilter, string]> = [
  ["all", "All"],
  ["flag", "Flags"],
  ["experiment", "Experiments"],
];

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
  return h.tr.key(item.key).children(
    h.td.children(
      h.a
        .class("lead", "mono")
        .attr("href", AdminRoute.print(AdminRoute.Flag({ params: { key: item.key } })))
        .children(item.key),
      item.config.description !== "" && h.span.class("sub").children(item.config.description),
    ),
    h.td.children(h.span.class("pill").children(item.kind)),
    h.td.children(h.span.class("pill", state.tone).children(state.text)),
    h.td.class("mono").children(servingText(item.config)),
    h.td.class("num").children(`${item.config.exposure}%`),
    h.td.class("num").children(item.version === 0 ? "—" : `v${item.version}`),
    h.td.children(
      item.version === 0 || item.updatedAt === null
        ? h.span.class("sub").children("never edited")
        : h.span
            .attr("title", exactTime(item.updatedAt))
            .children(
              relativeTime(item.updatedAt, h.props.now),
              h.span.class("sub").children(item.updatedBy ?? ""),
            ),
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
  },
  view: (h, model) => {
    const flags = h.queries.flags;
    const header = ({ column, label, num }: (typeof COLUMNS)[number]) =>
      h.th
        .key(column)
        .class(num === true && "num")
        .attr("aria-sort", model.column === column ? model.direction : "none")
        .children(
          h.button
            .attr("type", "button")
            .class("sort")
            .on("click", FlagsPageMessage.ClickedColumn({ column }))
            .children(label),
        );

    const table = (items: ReadonlyArray<FlagItem>) => {
      const rows = visibleFlags(items, model);
      return h.div.children(
        h.div.class("toolbar").children(
          Input(h, {
            props: { value: model.query },
            onUpdate: ({ value }) => FlagsPageMessage.UpdatedQuery({ value }),
          })
            .attr("type", "search")
            .attr("aria-label", "Search flags")
            .attr("placeholder", "Search key, description or who changed it"),
          h.label.children(
            h.span.class("label").children("Kind"),
            h.select
              .value(model.kind)
              .on("change", ({ value }) =>
                value === "all" || value === "flag" || value === "experiment"
                  ? FlagsPageMessage.PickedKind({ value })
                  : undefined,
              )
              .children(
                KINDS.map(([value, label]) =>
                  h.option.key(value).attr("value", value).children(label),
                ),
              ),
          ),
          h.span.class("sub").children(`${rows.length} of ${items.length} flags`),
        ),
        items.length === 0
          ? h.p
              .class("empty")
              .children("Nothing defined yet. Flags appear once the backend declares them.")
          : h.table
              .class("data")
              .children(
                h.caption.class("visually-hidden").children("Flags and experiments"),
                h.thead.children(h.tr.children(COLUMNS.map(header))),
                h.tbody.children(rows.map((item) => flagRow(h, item))),
              ),
      );
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.h1.children("Flags"),
          h.p
            .class("sub")
            .children(
              "Every experiment and remote flag the code declares, with its live configuration.",
            ),
        ),
      AsyncResult.isSuccess(flags)
        ? table(flags.value)
        : AsyncResult.isFailure(flags)
          ? h.p.class("problem").children("Couldn't load the flags. Reload to try again.")
          : h.p.class("sub").children("Loading…"),
    );
  },
});
