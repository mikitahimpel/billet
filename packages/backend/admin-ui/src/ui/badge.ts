import type { Html } from "@effect/ui/html";

export type Tone = "neutral" | "good" | "bad" | "warn" | "info";

/** A status: a word in a tone, with a dot when it is a live state rather than a label. */
export const Badge = <M>(
  h: Html.H<M>,
  options: { readonly tone: Tone; readonly text: string; readonly dot?: boolean },
) =>
  h.span
    .class("badge", options.tone !== "neutral" && options.tone)
    .children(
      options.dot === true && h.span.class("dot").attr("aria-hidden", "true"),
      options.text,
    );

export type Stage = "dev" | "prod" | "other";

export const stageOf = (environment: string): Stage =>
  environment === "prod" ? "prod" : environment === "dev" ? "dev" : "other";

/** The deployed stage, `DEV` in amber and `PROD` in red, filled so it never reads as a status. */
export const StageBadge = <M>(h: Html.H<M>, environment: string) =>
  h.span
    .class("badge", "stage", stageOf(environment))
    .attr("title", `This panel talks to the ${environment} Worker`)
    .children(environment.toUpperCase());
