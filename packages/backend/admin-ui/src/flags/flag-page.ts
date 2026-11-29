import { Html } from "@effect/ui/html";
import type { FlagChange } from "@billet/backend-flags/flag-config";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { exactTime, relativeTime } from "../ui/time.ts";
import { AdminRoute, oldPanel } from "../routes.ts";
import { diffConfig, showValue } from "./config-diff.ts";
import { FlagEditor } from "./flag-editor.ts";
import { stateOf } from "./flag-list.ts";
import { FlagHistory, type FlagItem, ListFlags } from "./flags-api.ts";

const FlagPageDef = Html.component({
  name: "FlagPage",
  props: Schema.Struct({ flagKey: ExperimentKey, now: Schema.Number }),
  model: Schema.Struct({}),
  message: Schema.Never,
  queries: {
    flags: { query: ListFlags, args: () => ({}) },
    history: { query: FlagHistory, args: ({ props }) => ({ key: props.flagKey }) },
  },
});

const historyList = FlagPageDef.fragment((h, changes: ReadonlyArray<FlagChange>) =>
  changes.length === 0
    ? h.p
        .class("empty")
        .children("No changes yet. Every save, start, stop and kill is listed here.")
    : h.ol
        .class("history")
        .children(
          changes.map((change) =>
            h.li
              .key(String(change.id))
              .children(
                h.p
                  .class("h-line")
                  .children(
                    h.b.children(change.by),
                    h.span.class("pill").children(change.action),
                    change.pairId !== undefined &&
                      h.span.class("mono").children(`pair ${change.pairId}`),
                    h.span
                      .attr("title", exactTime(change.at))
                      .children(relativeTime(change.at, h.props.now)),
                  ),
                h.ul
                  .class("diff")
                  .children(
                    diffConfig(change.before, change.after).map((row) =>
                      h.li
                        .key(row.path)
                        .children(
                          h.span.class("path").children(row.path),
                          row.before !== undefined &&
                            h.span.class("was").children(showValue(row.before)),
                          row.after !== undefined &&
                            h.span.class("now").children(showValue(row.after)),
                        ),
                    ),
                  ),
              ),
          ),
        ),
);

const pageHead = FlagPageDef.fragment((h, item: FlagItem) => {
  const state = stateOf(item.config);
  const about = `${item.kind} · ${item.variants.length} variants`;
  return h.header.class("page-head").children(
    h.nav
      .attr("aria-label", "Breadcrumbs")
      .class("crumbs")
      .children(
        h.a.attr("href", AdminRoute.print(AdminRoute.Flags())).children("Flags"),
        h.span.children(` / ${item.key}`),
      ),
    h.h1.children(
      h.span.class("mono").children(item.key),
      h.span.class("pill", state.tone).children(state.text),
    ),
    h.p
      .class("sub")
      .children(item.config.description === "" ? about : `${about} · ${item.config.description}`),
    item.kind === "experiment" &&
      h.a
        .class("button")
        .attr("href", oldPanel(`experiments/${item.key}`))
        .children("Results"),
  );
});

export const FlagPage = FlagPageDef.make({
  init: () => ({}),
  update: {},
  view: (h) => {
    const { flags, history } = h.queries;
    if (AsyncResult.isFailure(flags)) {
      return h.p.class("problem").children("Couldn't load the flag. Reload to try again.");
    }
    if (!AsyncResult.isSuccess(flags)) return h.p.class("sub").children("Loading…");
    const item = flags.value.find((candidate) => candidate.key === h.props.flagKey);
    if (item === undefined) {
      return h.div.children(
        h.h1.class("mono").children(h.props.flagKey),
        h.p.class("empty").children("No such flag. It may have been removed from the code."),
      );
    }
    return h.div.children(
      pageHead(h, item),
      h.div.class("narrow").children(
        FlagEditor(h, {
          key: item.key,
          props: { item, now: h.props.now },
        }),
      ),
      h.section.children(
        h.h2.children("Change history"),
        h.p.class("sub").children("Newest first, with who made each change"),
        AsyncResult.isSuccess(history)
          ? historyList(h, history.value)
          : AsyncResult.isFailure(history)
            ? h.p.class("problem").children("Couldn't load the history.")
            : h.p.class("sub").children("Loading…"),
      ),
    );
  },
});
