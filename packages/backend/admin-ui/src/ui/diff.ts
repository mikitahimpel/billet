import type { Html } from "@effect/ui/html";

export interface DiffRow {
  readonly path: string;
  readonly before: string | null;
  readonly after: string | null;
}

/** Field by field, what was live and what replaces it; a missing side reads "—". */
export const DiffTable = <M>(
  h: Html.H<M>,
  options: {
    readonly rows: ReadonlyArray<DiffRow>;
    readonly beforeLabel: string;
    readonly afterLabel: string;
  },
) =>
  h.table.class("diff").children(
    h.thead.children(
      h.tr.children(
        h.th.attr("scope", "col").children("Field"),
        h.th.attr("scope", "col").children(options.beforeLabel),
        h.th.attr("scope", "col").children(options.afterLabel),
      ),
    ),
    h.tbody.children(
      options.rows.length === 0 &&
        h.tr.children(h.td.class("empty").attr("colspan", "3").children("No field changed.")),
      options.rows.map((row) =>
        h.tr
          .key(row.path)
          .children(
            h.td.class("path").children(row.path),
            h.td.class("was", row.before === null && "empty").children(row.before ?? "—"),
            h.td.class("now", row.after === null && "empty").children(row.after ?? "—"),
          ),
      ),
    ),
  );
