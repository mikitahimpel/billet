import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";
import { Icon, type IconName } from "./icons.ts";

/** What a page or a table shows when it has nothing, or failed to load. `actions` go under the
 * words, such as "Clear search" or "Try again". */
export const EmptyState = <M, C extends View.Children<M> = never>(
  h: Html.H<M>,
  options: {
    readonly icon: IconName;
    readonly title: string;
    readonly body?: string;
    readonly tone?: "bad";
    readonly boxed?: boolean;
    readonly actions?: C;
  },
) =>
  h.div
    .class("state", options.tone === "bad" && "bad", options.boxed === true && "boxed")
    .attr("role", options.tone === "bad" ? "alert" : "status")
    .children(
      h.span.class("state-icon").children(Icon(h, options.icon)),
      h.h3.children(options.title),
      options.body !== undefined && h.p.children(options.body),
      options.actions !== undefined && h.div.class("actions").children(options.actions),
    );

/** A failed load, with a retry that refetches the panel's queries. */
export const ErrorState = <M>(
  h: Html.H<M>,
  options: { readonly what: string; readonly onRetry: M; readonly retrying: boolean },
) =>
  EmptyState(h, {
    icon: "alert",
    tone: "bad",
    boxed: true,
    title: `Couldn't load ${options.what}`,
    body: "The Worker didn't answer as expected. Nothing on this page changed.",
    actions: [
      h.button
        .attr("type", "button")
        .class("button")
        .disabled(options.retrying)
        .on("click", options.onRetry)
        .children(Icon(h, "reload"), options.retrying ? "Retrying…" : "Try again"),
    ],
  });

/** A few skeleton lines for a block that is still loading. */
export const LoadingBlock = <M>(h: Html.H<M>, label: string) =>
  h.div
    .class("card", "card-body")
    .attr("aria-busy", "true")
    .attr("aria-label", label)
    .children(
      h.span.class("skeleton", "short"),
      h.span.class("skeleton"),
      h.span.class("skeleton", "mid"),
    );
