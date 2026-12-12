import type { Html } from "@effect/ui/html";
import { AdminRoute } from "../routes.ts";
import { Badge, type Tone } from "../ui/badge.ts";
import { DiffTable } from "../ui/diff.ts";
import { EmptyState } from "../ui/states.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { diffRows } from "./config-diff.ts";
import { type FlagChange } from "@billet/contracts-domain/flag-config";

const ACTION_TONES: Readonly<Record<FlagChange["action"], Tone>> = {
  edit: "neutral",
  start: "good",
  stop: "neutral",
  kill: "bad",
  unkill: "good",
  override: "info",
  "clear-override": "info",
};

/** A flag's changes, newest first, each with who made it and its field-by-field diff.
 * `showKey` names the flag on each line, for a list that mixes flags. */
export const FlagHistoryList = <M>(
  h: Html.H<M>,
  options: {
    readonly changes: ReadonlyArray<FlagChange>;
    readonly now: number;
    readonly showKey?: boolean;
  },
) =>
  options.changes.length === 0
    ? EmptyState(h, {
        icon: "inbox",
        boxed: true,
        title: "No changes yet",
        body: "Every save, start, stop and kill is listed here with who made it.",
      })
    : h.ol.class("history").children(
        options.changes.map((change) =>
          h.li.key(String(change.id)).children(
            h.div.class("history-line").children(
              Badge(h, { tone: ACTION_TONES[change.action], text: change.action }),
              h.span.class("who").children(change.by),
              options.showKey === true &&
                h.a
                  .class("mono")
                  .attr("href", AdminRoute.print(AdminRoute.Flag({ params: { key: change.key } })))
                  .children(change.key),
              change.pairId !== undefined &&
                h.span.class("mono", "muted").children(`pair ${change.pairId}`),
              h.time
                .attr("datetime", new Date(change.at).toISOString())
                .attr("title", exactTime(change.at))
                .children(relativeTime(change.at, options.now)),
            ),
            DiffTable(h, {
              rows: diffRows(change.before, change.after),
              beforeLabel: "Before",
              afterLabel: "After",
            }),
          ),
        ),
      );
