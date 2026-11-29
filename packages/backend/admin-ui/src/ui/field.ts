import type { View } from "@effect/ui";
import type { Html } from "@effect/ui/html";
import { Icon } from "./icons.ts";

/** A labelled control with its hint and its problem. The label wraps the control, so a click on
 * the words focuses it without an id. */
export const Field = <M, C extends View.Children<M>>(
  h: Html.H<M>,
  options: {
    readonly label: string;
    readonly hint?: string | undefined;
    readonly problem?: string | undefined;
    readonly children: C;
  },
) =>
  h.label
    .class("field")
    .children(
      h.span.class("field-label").children(options.label),
      options.children,
      options.problem !== undefined &&
        h.span.class("field-problem").children(Icon(h, "alert"), options.problem),
      options.hint !== undefined && h.span.class("field-hint").children(options.hint),
    );

/** A group of controls under one name, such as checkboxes, which a single label can't wrap. */
export const FieldGroup = <M, C extends View.Children<M>>(
  h: Html.H<M>,
  options: { readonly label: string; readonly hint?: string; readonly children: C },
) =>
  h.div
    .class("field")
    .attr("role", "group")
    .attr("aria-label", options.label)
    .children(
      h.span.class("field-label").attr("aria-hidden", "true").children(options.label),
      options.children,
      options.hint !== undefined && h.span.class("field-hint").children(options.hint),
    );

/** A titled block of a form or a page, as a bordered card. */
export const Card = <M, C extends View.Children<M>>(
  h: Html.H<M>,
  options: {
    readonly title: string;
    readonly description?: string;
    readonly label?: string;
    readonly children: C;
  },
) =>
  h.section
    .class("card")
    .attr("aria-label", options.label ?? options.title)
    .children(
      h.header
        .class("card-head")
        .children(
          h.div.children(
            h.h2.children(options.title),
            options.description !== undefined && h.p.children(options.description),
          ),
        ),
      h.div.class("card-body").children(options.children),
    );

/** A one-line message across a form or a page, with an optional action under it. */
export const Banner = <M, C extends View.Children<M>>(
  h: Html.H<M>,
  options: { readonly tone: "bad" | "warn" | "info" | "good"; readonly children: C },
) =>
  h.div
    .class("banner", options.tone)
    .attr("role", options.tone === "info" || options.tone === "good" ? "status" : "alert")
    .children(
      Icon(h, options.tone === "info" ? "info" : options.tone === "good" ? "check" : "alert"),
      h.div.children(options.children),
    );
