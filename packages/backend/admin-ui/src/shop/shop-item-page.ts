import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { ListShopItems, ShopHistory } from "./shop-api.ts";
import { ShopEditor } from "./shop-editor.ts";
import { newForm, newSortOrder } from "./shop-form.ts";
import { changesOf, priceChange } from "./shop-list.ts";
import { pageTitle } from "../ui/page-title.ts";

export const ShopItemPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const ShopItemPageDef = Html.component({
  name: "ShopItemPage",
  /** `id` null is a new item. */
  props: Schema.Struct({ id: Schema.NullOr(Schema.String), now: Schema.Number }),
  model: Schema.Struct({}),
  message: ShopItemPageMessage,
  queries: {
    items: { query: ListShopItems, args: () => ({}) },
    history: { query: ShopHistory, args: () => ({}) },
  },
});

const allItems = AdminRoute.print(AdminRoute.Shop());

export const ShopItemPage = ShopItemPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const { items, history } = h.queries;
    const { id, now } = h.props;
    const retrying = h.isRunning(ReloadPanel);
    if (AsyncResult.isFailure(items)) {
      return ErrorState(h, {
        what: "the shop",
        status: failedStatus(items),
        onRetry: ShopItemPageMessage.ClickedRetry(),
        retrying,
      });
    }
    if (!AsyncResult.isSuccess(items)) return LoadingBlock(h, "Loading the item");

    const found = id === null ? null : items.value.find((entry) => entry.item.id === id);
    if (found === undefined) {
      // Just after a create the list may still be the one read before it.
      if (items.waiting) return LoadingBlock(h, "Loading the item");
      return EmptyState(h, {
        icon: "inbox",
        boxed: true,
        title: "No such item",
        body: "Pick one from the shop list.",
        actions: [h.a.class("button").attr("href", allItems).children("All items")],
      });
    }

    const head = h.header
      .class("page-head")
      .children(
        h.div.children(
          found === null
            ? pageTitle(h).children("New item")
            : pageTitle(h).children(
                found.item.name,
                h.span.class("mono", "faint").children(found.item.id),
                found.active
                  ? Badge(h, { tone: "good", text: "active", dot: true })
                  : Badge(h, { tone: "neutral", text: "inactive" }).class("outline"),
              ),
          found !== null && h.p.children(`${found.item.kind} · ${found.item.section}`),
        ),
      );

    const editor = ShopEditor(h, {
      key: id ?? "new",
      props: {
        saved: found,
        start: newForm(items.value),
        sortOrder: newSortOrder(items.value),
        now,
      },
    });

    if (found === null) return h.div.children(head, editor);

    const mine = AsyncResult.isSuccess(history) ? changesOf(history.value, found.item.id) : [];
    const historyBody = AsyncResult.isFailure(history)
      ? ErrorState(h, {
          what: "the history",
          status: failedStatus(history),
          onRetry: ShopItemPageMessage.ClickedRetry(),
          retrying,
        })
      : !AsyncResult.isSuccess(history)
        ? LoadingBlock(h, "Loading the history")
        : mine.length === 0
          ? EmptyState(h, {
              icon: "inbox",
              boxed: true,
              title: "No changes yet",
              body: "The item is as the migration seeded it.",
            })
          : TableFrame(h).children(
              h.table
                .class("data")
                .children(
                  h.caption.class("visually-hidden").children("Saves of this item, newest first"),
                  h.thead.children(
                    h.tr.children(
                      h.th.attr("scope", "col").children("When"),
                      h.th.attr("scope", "col").children("Who"),
                      h.th.attr("scope", "col").children("What"),
                      h.th.attr("scope", "col").class("num").children("Price"),
                    ),
                  ),
                  h.tbody.children(
                    mine.map((change) =>
                      h.tr
                        .key(String(change.id))
                        .children(
                          h.td.children(
                            h.time
                              .attr("datetime", new Date(change.at).toISOString())
                              .attr("title", exactTime(change.at))
                              .children(relativeTime(change.at, now)),
                          ),
                          h.td.children(change.by),
                          h.td.children(change.action),
                          h.td.class("num").children(priceChange(change)),
                        ),
                    ),
                  ),
                ),
            );

    return h.div.children(
      head,
      editor,
      PageSection(h, {
        title: "History",
        description: "Every save of this item, newest first.",
        children: [historyBody],
      }),
    );
  },
});
