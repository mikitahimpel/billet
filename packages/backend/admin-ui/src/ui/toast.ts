import type { Html } from "@effect/ui/html";
import { Effect, Schema } from "effect";
import { Icon } from "./icons.ts";

/** A short note that something finished. `id` lets a timer dismiss only the toast it was set
 * for, never a newer one. */
export const Toast = Schema.Struct({
  id: Schema.Number,
  tone: Schema.Literals(["good", "warn", "bad"]),
  title: Schema.String,
  detail: Schema.String,
});
export type Toast = typeof Toast.Type;

/** Long enough to read two lines; it pauses for nobody, so it never carries the only copy. */
export const TOAST_DURATION = "5 seconds";

export const toastTimer = <Msg>(message: Msg) =>
  Effect.sleep(TOAST_DURATION).pipe(Effect.as(message));

/** The corner the toasts stack in. Polite: a screen reader reads it after what it is saying. */
export const ToastRegion = <M>(
  h: Html.H<M>,
  options: { readonly toast: Toast | null; readonly onDismiss: M },
) =>
  h.div
    .class("toasts")
    .attr("role", "status")
    .attr("aria-live", "polite")
    .children(
      options.toast !== null &&
        h.div
          .key(String(options.toast.id))
          .class("toast", options.toast.tone)
          .children(
            Icon(h, options.toast.tone === "good" ? "check" : "alert"),
            h.div.children(
              h.span.class("title").children(options.toast.title),
              options.toast.detail !== "" && h.span.class("detail").children(options.toast.detail),
            ),
            h.button
              .attr("type", "button")
              .class("button", "ghost", "small", "icon-only")
              .attr("aria-label", "Dismiss")
              .on("click", options.onDismiss)
              .children(Icon(h, "close")),
          ),
    );
