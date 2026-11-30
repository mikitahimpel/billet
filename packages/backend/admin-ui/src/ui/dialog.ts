import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";

/** A modal on the native `<dialog>`: the browser gives it the top layer, the focus trap and
 * Escape, and nothing sets an inline style, which the Worker's CSP would block. The Model owns
 * `open`; Escape and the close button both send `onCancel`. */
export const Dialog = <M, B extends View.Children<M>, F extends View.Children<M>>(
  h: Html.H<M>,
  options: {
    readonly open: boolean;
    readonly title: string;
    readonly description?: string;
    readonly onCancel: M;
    readonly body: B;
    readonly footer: F;
  },
) =>
  h.dialog
    .class("dialog")
    .attr("aria-label", options.title)
    .modal(options.open)
    .on("cancel", () => options.onCancel)
    .children(
      h.header
        .class("dialog-head")
        .children(
          h.h2.children(options.title),
          options.description !== undefined && h.p.children(options.description),
        ),
      h.div.class("dialog-body").children(options.body),
      h.footer.class("dialog-foot").children(options.footer),
    );
