import type { Html } from "@effect/ui/html";

/** A page's `h1`. `BrowserRouter` focuses the `[autofocus]` element after each navigation, so a
 * screen reader starts at the new page's title instead of the link that led there. */
export const pageTitle = <M>(h: Html.H<M>) => h.h1.attr("tabindex", "-1").attr("autofocus", "");
