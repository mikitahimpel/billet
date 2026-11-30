import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";
import { Cause, Option } from "effect";
import { AsyncResult } from "effect/reactivity";
import { AdminApiError } from "./admin-http.ts";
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

/** The HTTP status of the first failed result, 0 for no answer, `null` when none failed or the
 * failure isn't an answer from the Worker. */
export const failedStatus = (
  ...results: ReadonlyArray<AsyncResult.AsyncResult<unknown, unknown>>
): number | null => {
  for (const result of results) {
    if (!AsyncResult.isFailure(result)) continue;
    const error = Cause.findErrorOption(result.cause);
    if (Option.isSome(error) && error.value instanceof AdminApiError) return error.value.status;
    return null;
  }
  return null;
};

const HTTP_OK = 200;
const HTTP_FORBIDDEN = 403;
const HTTP_NOT_FOUND = 404;
const HTTP_UNAVAILABLE = 503;
const NO_ANSWER = 0;

/** Why a load failed, in words, by the status the Worker gave: the old panel's `errorText`. */
const failureOf = (what: string, status: number | null) => {
  switch (status) {
    case NO_ANSWER:
      return {
        title: `Couldn't load ${what}`,
        body: "Can't reach the server. Check your connection and try again.",
      };
    case HTTP_FORBIDDEN:
      return {
        title: "Not authorised",
        body: "Not authorised through Cloudflare Access. Sign in again, then try again.",
      };
    case HTTP_NOT_FOUND:
      return { title: `Couldn't load ${what}`, body: "Not found." };
    case HTTP_UNAVAILABLE:
      return {
        title: `Couldn't load ${what}`,
        body: "The server couldn't read its data (D1 may be down). Try again in a minute.",
      };
    case HTTP_OK:
      return {
        title: `Couldn't load ${what}`,
        body: "The Worker answered in a shape this page can't read. Nothing on this page changed.",
      };
    default:
      return {
        title: `Couldn't load ${what}`,
        body: "The Worker didn't answer as expected. Nothing on this page changed.",
      };
  }
};

/** A failed load, saying why, with a retry that refetches the panel's queries. `status` comes
 * from `failedStatus`. */
export const ErrorState = <M>(
  h: Html.H<M>,
  options: {
    readonly what: string;
    readonly status: number | null;
    readonly onRetry: M;
    readonly retrying: boolean;
  },
) => {
  const failure = failureOf(options.what, options.status);
  return EmptyState(h, {
    icon: "alert",
    tone: "bad",
    boxed: true,
    title: failure.title,
    body: failure.body,
    actions: [
      h.button
        .attr("type", "button")
        .class("button")
        .disabled(options.retrying)
        .on("click", options.onRetry)
        .children(Icon(h, "reload"), options.retrying ? "Retrying…" : "Try again"),
    ],
  });
};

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
