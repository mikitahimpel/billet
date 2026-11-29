import { Router, UiSchema } from "@effect/ui";
import { Input } from "@effect/ui-kit";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { FlagEditor } from "./flag-editor.ts";
import { type FlagItem, ListFlags } from "./flags-api.ts";
import { SortColumn, visibleFlags } from "./flags-table.ts";
import { AdminRoute } from "./routes.ts";

const DAY_FORMAT = new Intl.DateTimeFormat("en", {
  day: "numeric",
  month: "short",
  year: "numeric",
});

const changedOn = (at: number | null): string => (at === null ? "never" : DAY_FORMAT.format(at));

export const AppMessage = UiSchema.TaggedEnum({
  ChangedRoute: { route: AdminRoute },
  UpdatedQuery: { value: Schema.String },
  ClickedColumn: { column: Schema.Literals(SortColumn) },
  SavedFlag: {},
});

const AppDef = Html.component({
  name: "App",
  props: Schema.Struct({ route: AdminRoute }),
  model: Schema.Struct({
    route: AdminRoute,
    query: Schema.String,
    sort: Schema.Struct({ column: Schema.Literals(SortColumn), descending: Schema.Boolean }),
  }),
  message: AppMessage,
  queries: { flags: { query: ListFlags, args: () => ({}) } },
});

const statusPill = AppDef.fragment((h, item: FlagItem) =>
  item.config.killed
    ? h.span.class("pill", "killed").children("killed")
    : h.span.class("pill", item.config.status).children(item.config.status),
);

export const App = AppDef.make({
  init: ($) => ({
    route: $.props.route,
    query: "",
    sort: { column: "key", descending: false },
  }),
  update: {
    ChangedRoute: ($, { route }) => $.evolve({ route }),
    UpdatedQuery: ($, { value }) => $.evolve({ query: value }),
    ClickedColumn: ($, { column }) =>
      $.evolve({
        sort: (sort) => ({
          column,
          descending: sort.column === column ? !sort.descending : false,
        }),
      }),
    SavedFlag: ($) => $.model,
  },
  subscriptions: ({ model }) => [
    Router.subscription(AdminRoute, model.route, (route) => AppMessage.ChangedRoute({ route })),
  ],
  view: (h, model) => {
    const flags = h.queries.flags;
    const header = (label: string, column: SortColumn) =>
      h.th
        .key(column)
        .attr(
          "aria-sort",
          model.sort.column !== column
            ? "none"
            : model.sort.descending
              ? "descending"
              : "ascending",
        )
        .children(
          h.button.class("sort").on("click", AppMessage.ClickedColumn({ column })).children(label),
        );

    const list = (items: ReadonlyArray<FlagItem>) =>
      h.div(
        h.div.class("toolbar").children(
          Input(h, {
            props: { value: model.query },
            onUpdate: ({ value }) => AppMessage.UpdatedQuery({ value }),
          })
            .attr("type", "search")
            .attr("aria-label", "Search flags")
            .attr("placeholder", "Search key or description"),
        ),
        h.table
          .class("data")
          .children(
            h.thead(
              h.tr(
                header("Key", "key"),
                header("Kind", "kind"),
                header("State", "status"),
                h.th("Serves"),
                header("Exposure", "exposure"),
                header("Version", "version"),
                header("Changed", "updatedAt"),
              ),
            ),
            h.tbody(
              visibleFlags(items, model.query, model.sort).map((item) =>
                h.tr
                  .key(item.key)
                  .children(
                    h.td(
                      h.a
                        .attr(
                          "href",
                          AdminRoute.print(AdminRoute.Flag({ params: { key: item.key } })),
                        )
                        .children(item.key),
                    ),
                    h.td(item.kind),
                    h.td(statusPill(h, item)),
                    h.td(item.config.default),
                    h.td.class("num").children(`${item.config.exposure}%`),
                    h.td.class("num").children(String(item.version)),
                    h.td
                      .attr(
                        "title",
                        item.updatedAt === null ? "" : new Date(item.updatedAt).toISOString(),
                      )
                      .children(
                        changedOn(item.updatedAt),
                        item.updatedBy !== null &&
                          h.span.class("muted").children(` · ${item.updatedBy}`),
                      ),
                  ),
              ),
            ),
          ),
      );

    const detail = (items: ReadonlyArray<FlagItem>, key: string) => {
      const item = items.find((candidate) => candidate.key === key);
      if (item === undefined) return h.p(`No flag ${key}.`);
      return h.div(
        h.p(h.a.attr("href", AdminRoute.print(AdminRoute.Flags())).children("← Flags")),
        h.h2(item.key),
        h.p.class("muted").children(`${item.kind} · version ${item.version}`),
        FlagEditor(h, {
          key: `${item.key}@${item.version}`,
          props: { item },
          onEmit: { Saved: () => AppMessage.SavedFlag() },
        }),
      );
    };

    const body = AsyncResult.isSuccess(flags)
      ? AdminRoute.match(model.route, {
          Flags: () => list(flags.value),
          Flag: ({ params }) => detail(flags.value, params.key),
          NotFound: () => h.p("Not found."),
        })
      : AsyncResult.isFailure(flags)
        ? h.p.class("problem").children("Could not load the flags. Reload to try again.")
        : h.p.class("muted").children("Loading…");

    return h.div.class("shell").children(
      h.nav
        .class("sidebar")
        .attr("aria-label", "Pages")
        .children(
          h.strong("billet admin"),
          h.a
            .attr("href", AdminRoute.print(AdminRoute.Flags()))
            .attr("aria-current", "page")
            .children("Flags"),
          h.a.attr("href", "/admin/").children("Old panel"),
        ),
      h.main(h.h1("Flags"), body),
    );
  },
});
