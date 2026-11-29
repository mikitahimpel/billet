import type { Html } from "@effect/ui/html";
import { Icon } from "./icons.ts";
import type { SortDirection } from "./sort.ts";

/** A column header that sorts on click; `aria-sort` tells both the reader and the arrow. */
export const SortHeader = <M>(
  h: Html.H<M>,
  options: {
    readonly label: string;
    readonly sorted: SortDirection | null;
    readonly numeric?: boolean;
    readonly optional?: boolean;
    readonly onClick: M;
  },
) =>
  h.th
    .attr("scope", "col")
    .class(options.numeric === true && "num", options.optional === true && "optional")
    .attr("aria-sort", options.sorted ?? "none")
    .children(
      h.button
        .attr("type", "button")
        .class("sort")
        .on("click", options.onClick)
        .children(options.label, Icon(h, "chevronUp")),
    );

/** One choice of a segmented control: a native radio, so arrow keys move between them. */
export interface Segment<V extends string> {
  readonly value: V;
  readonly label: string;
  readonly count?: number | undefined;
}

export const Segmented = <M, V extends string>(
  h: Html.H<M>,
  options: {
    readonly name: string;
    readonly label: string;
    readonly value: V;
    readonly segments: ReadonlyArray<Segment<V>>;
    readonly onPick: (value: V) => M;
  },
) =>
  h.div
    .class("segmented")
    .attr("role", "radiogroup")
    .attr("aria-label", options.label)
    .children(
      options.segments.map((segment) =>
        h.label.key(segment.value).children(
          h.input
            .attr("type", "radio")
            .attr("name", options.name)
            .attr("value", segment.value)
            .checked(segment.value === options.value)
            .on("change", () => options.onPick(segment.value)),
          segment.label,
          segment.count !== undefined && h.span.class("count").children(String(segment.count)),
        ),
      ),
    );

/** The frame a table sits in: a hairline box that scrolls sideways on a narrow screen. */
export const TableFrame = <M>(h: Html.H<M>) => h.div.class("table-wrap");

/** Skeleton rows while a table loads, as many columns as it will have. */
export const SkeletonRows = <M>(h: Html.H<M>, columns: number, rows = 6) =>
  h.tbody.children(
    Array.from({ length: rows }, (_, row) =>
      h.tr
        .key(String(row))
        .children(
          Array.from({ length: columns }, (_, column) =>
            h.td
              .key(String(column))
              .children(
                h.span
                  .class("skeleton", column === 0 ? "mid" : "short")
                  .attr("aria-hidden", "true"),
              ),
          ),
        ),
    ),
  );
