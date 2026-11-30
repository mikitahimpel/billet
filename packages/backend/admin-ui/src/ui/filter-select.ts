import type { Html } from "@effect/ui/html";

export interface FilterOption {
  readonly value: string;
  readonly label: string;
}

/** A labelled `<select>` in a page's filter bar. `all`, when given, is the first option and
 * stands for no filter, with the value "". */
export const FilterSelect = <M>(
  h: Html.H<M>,
  options: {
    readonly label: string;
    readonly value: string;
    readonly all?: string;
    readonly options: ReadonlyArray<FilterOption>;
    readonly onPick: (value: string) => M;
  },
) =>
  h.label.class("filter").children(
    h.span.class("filter-label").children(options.label),
    h.select
      .class("select")
      .value(options.value)
      .on("change", ({ value }) => options.onPick(value))
      .children(
        options.all !== undefined && h.option.key("").attr("value", "").children(options.all),
        options.options.map((option) =>
          h.option.key(option.value).attr("value", option.value).children(option.label),
        ),
      ),
  );

/** The row of filters above a table or chart. */
export const FilterBar = <M>(h: Html.H<M>) => h.div.class("toolbar");
