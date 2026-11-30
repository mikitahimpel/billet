import { UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { Badge } from "./badge.ts";
import { formatMoment } from "./format.ts";
import { Icon } from "./icons.ts";
import {
  ALL,
  filterMatches,
  nextSort,
  RecordColumn,
  type RecordPart,
  RecordRow,
  visibleRecords,
} from "./records.ts";
import { SortDirection } from "./sort.ts";
import { EmptyState } from "./states.ts";
import { Segmented, SortHeader, TableFrame } from "./table.ts";
import { exactTime, relativeTime } from "./time.ts";

export const RecordTableMessage = UiSchema.TaggedEnum({
  UpdatedQuery: { value: Schema.String },
  PickedFilter: { value: Schema.String },
  ClickedColumn: { index: Schema.Int },
  ClickedClear: {},
});

const Segment = Schema.Struct({ value: Schema.String, label: Schema.String });

const RecordTableDef = Html.component({
  name: "RecordTable",
  props: Schema.Struct({
    /** Read by a screen reader as the table's name, and the search box's label. */
    caption: Schema.String,
    /** What a row is, plural: "12 purchases". */
    noun: Schema.String,
    columns: Schema.Array(RecordColumn),
    rows: Schema.Array(RecordRow),
    now: Schema.Number,
    /** The column sorted at first, or `null` for the order the server sent. */
    sortColumn: Schema.NullOr(Schema.Int),
    sortDirection: SortDirection,
    placeholder: Schema.String,
    /** A segmented filter over the rows' `tags`; its first segment should be `all`. */
    filter: Schema.NullOr(Schema.Struct({ label: Schema.String, segments: Schema.Array(Segment) })),
    emptyTitle: Schema.String,
    emptyBody: Schema.NullOr(Schema.String),
  }),
  model: Schema.Struct({
    query: Schema.String,
    filter: Schema.String,
    column: Schema.NullOr(Schema.Int),
    direction: SortDirection,
  }),
  message: RecordTableMessage,
});

const partView = RecordTableDef.fragment((h, part: RecordPart, index: number) => {
  const key = String(index);
  switch (part._tag) {
    case "Text":
      return h.span
        .key(key)
        .class(part.mono && "mono")
        .children(part.text);
    case "Link":
      return h.a
        .key(key)
        .class(part.mono && "mono")
        .attr("href", part.href)
        .children(part.text);
    case "Pill":
      return Badge(h, { tone: part.tone, text: part.text })
        .key(key)
        .class(part.outline && "outline");
    case "Moment":
      return h.time
        .key(key)
        .attr("datetime", new Date(part.at).toISOString())
        .attr("title", exactTime(part.at))
        .children(
          part.style === "relative" ? relativeTime(part.at, h.props.now) : formatMoment(part.at),
        );
  }
});

const rowView = RecordTableDef.fragment((h, row: RecordRow) =>
  h.tr.key(row.key).children(
    row.cells.map((cell, index) => {
      const column = h.props.columns[index];
      return h.td
        .key(String(index))
        .class(
          column?.numeric === true && "num",
          column?.optional === true && "optional",
          cell.parts.length === 0 && "faint",
        )
        .children(
          cell.parts.length === 0
            ? "—"
            : h.span
                .class("record-parts")
                .children(cell.parts.map((part, at) => partView(h, part, at))),
        );
    }),
  ),
);

/** A table with search, an optional filter and sortable headers, drawn from rows as data. */
export const RecordTable = RecordTableDef.make({
  init: ($) => ({
    query: "",
    filter: ALL,
    column: $.props.sortColumn,
    direction: $.props.sortDirection,
  }),
  update: {
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    PickedFilter: ($, { value }) => $.evolve({ filter: value }),
    ClickedColumn: ($, { index }) => {
      const first = $.props.rows[0]?.cells[index]?.sort;
      return $.evolve(nextSort($.model, index, typeof first === "number"));
    },
    ClickedClear: ($) => $.evolve({ query: "", filter: ALL }),
  },
  view: (h, model) => {
    const { caption, noun, columns, rows, filter } = h.props;
    if (rows.length === 0) {
      return EmptyState(h, {
        icon: "inbox",
        boxed: true,
        title: h.props.emptyTitle,
        ...(h.props.emptyBody === null ? {} : { body: h.props.emptyBody }),
      });
    }
    const visible = visibleRecords(rows, model);

    const toolbar = h.div.class("toolbar").children(
      h.div.class("search").children(
        Icon(h, "search"),
        Input(h, {
          props: { value: model.query },
          onUpdate: ({ value }) => RecordTableMessage.UpdatedQuery({ value }),
        })
          .class("input")
          .attr("type", "search")
          .attr("aria-label", `Search ${caption.toLowerCase()}`)
          .attr("placeholder", h.props.placeholder),
      ),
      filter !== null &&
        Segmented(h, {
          name: `${caption}-filter`,
          label: filter.label,
          value: model.filter,
          segments: filter.segments.map((segment) => ({
            value: segment.value,
            label: segment.label,
            count: rows.filter((row) => filterMatches(row, segment.value)).length,
          })),
          onPick: (value) => RecordTableMessage.PickedFilter({ value }),
        }),
      h.span
        .class("count")
        .attr("aria-live", "polite")
        .children(
          visible.length === rows.length
            ? `${rows.length} ${noun}`
            : `${visible.length} of ${rows.length}`,
        ),
    );

    return h.div.class("stack", "record-table").children(
      toolbar,
      TableFrame(h).children(
        h.table.class("data").children(
          h.caption.class("visually-hidden").children(caption),
          h.thead.children(
            h.tr.children(
              columns.map((column, index) =>
                SortHeader(h, {
                  label: column.label,
                  sorted: model.column === index ? model.direction : null,
                  numeric: column.numeric,
                  optional: column.optional,
                  onClick: RecordTableMessage.ClickedColumn({ index }),
                }).key(String(index)),
              ),
            ),
          ),
          h.tbody.children(visible.map((row) => rowView(h, row))),
        ),
        visible.length === 0 &&
          EmptyState(h, {
            icon: "search",
            title: "Nothing matches",
            body: "Try another word, or clear the search.",
            actions: [
              h.button
                .attr("type", "button")
                .class("button", "small")
                .on("click", RecordTableMessage.ClickedClear())
                .children("Clear filters"),
            ],
          }),
      ),
    );
  },
});
