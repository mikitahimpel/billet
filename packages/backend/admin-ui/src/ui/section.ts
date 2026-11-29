import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";

/** A titled part of a page, unboxed: its heading, a line on what it holds, then its content. */
export const PageSection = <M, C extends View.Children<M>, A extends View.Children<M> = never>(
  h: Html.H<M>,
  options: {
    readonly title: string;
    readonly description?: string | undefined;
    readonly actions?: A;
    readonly children: C;
  },
) =>
  h.section
    .class("page-section")
    .attr("aria-label", options.title)
    .children(
      h.header.children(
        h.div.children(
          h.h2.children(options.title),
          options.description !== undefined && h.p.children(options.description),
        ),
        options.actions !== undefined && h.div.class("actions").children(options.actions),
      ),
      options.children,
    );
