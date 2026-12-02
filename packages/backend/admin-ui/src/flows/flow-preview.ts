import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Answers } from "@billet/contracts-flows/answers";
import { Flow, type Step, StepId } from "@billet/contracts-flows/flow";
import { Schema } from "effect";
import { Segmented } from "../ui/table.ts";
import { advance, back, type PreviewRun, runThrough, startRun, stepOf } from "./preview-run.ts";

const Width = Schema.Literals(["phone", "desktop"]);
type Width = typeof Width.Type;

export const FlowPreviewMessage = UiSchema.TaggedEnum({
  PickedWidth: { value: Width },
  ClickedOption: { option: Schema.String },
  ClickedScale: { value: Schema.Number },
  ClickedContinue: {},
  ClickedPay: {},
  ClickedBack: {},
  ClickedRestart: {},
  ClickedRunThrough: {},
});

const PreviewModel = Schema.Struct({
  width: Width,
  at: StepId,
  answers: Answers,
  trail: Schema.Array(StepId),
  /** The options ticked on a multi choice before Continue. */
  ticked: Schema.Array(Schema.String),
  /** The last "Run through", step by step, so the owner sees which branch it took. */
  walked: Schema.Array(StepId),
});

const FlowPreviewDef = Html.component({
  name: "FlowPreview",
  /** The definition as the editor holds it now, saved or not. */
  props: Schema.Struct({ flow: Flow }),
  model: PreviewModel,
  message: FlowPreviewMessage,
});

type Model = typeof PreviewModel.Type;

const runOf = (model: Model): PreviewRun => ({
  at: model.at,
  answers: model.answers,
  trail: model.trail,
});

const withRun = (run: PreviewRun) => ({
  at: run.at,
  answers: run.answers,
  trail: run.trail,
  ticked: [],
});

/** `{partner}` as a visitor who typed no name reads it. */
const copy = (text: string) => text.replaceAll("{partner}", "your partner");

const stepBody = FlowPreviewDef.fragment((h, step: Step, ticked: ReadonlyArray<string>) => {
  const continueButton = (label: string, disabled = false) =>
    h.button
      .attr("type", "button")
      .class("button", "primary")
      .disabled(disabled)
      .on("click", FlowPreviewMessage.ClickedContinue())
      .children(label);
  switch (step._tag) {
    case "Intro":
    case "Info":
    case "InvitePartner":
    case "Success":
      return h.div.children(
        h.h3.children(copy(step.title)),
        h.p.children(copy(step.body)),
        continueButton("Continue"),
      );
    case "GetTheApp":
      return h.div.children(
        h.h3.children(copy(step.title)),
        h.p.children(copy(step.body)),
        h.p.class("faint").children("The end of this path."),
      );
    case "AgeCheck":
      return h.div.children(
        h.h3.children(copy(step.title)),
        h.p.class("faint").children("The age ranges are fixed in code; the preview takes 18+."),
        continueButton("18 or older"),
      );
    case "Result":
      return h.div.children(
        h.h3.children(copy(step.title)),
        step.sections.map((section, index) =>
          section._tag === "Text"
            ? h.div
                .key(String(index))
                .children(h.h4.children(copy(section.title)), h.p.children(copy(section.body)))
            : h.div
                .key(String(index))
                .children(
                  h.h4.children(copy(section.title)),
                  h.p.class("faint").children(`Answers read back: ${section.topics.join(", ")}`),
                ),
        ),
        continueButton("Continue"),
      );
    case "Paywall":
      return h.div.children(
        h.h3.children(copy(step.title)),
        h.ul.children(step.benefits.map((benefit) => h.li.key(benefit).children(copy(benefit)))),
        h.div
          .class("actions")
          .children(
            h.button
              .attr("type", "button")
              .class("button", "primary")
              .on("click", FlowPreviewMessage.ClickedPay())
              .children("Pay (test)"),
            h.button
              .attr("type", "button")
              .class("button")
              .on("click", FlowPreviewMessage.ClickedContinue())
              .children(copy(step.skip.label)),
          ),
      );
    case "SingleChoice":
      return h.div.children(
        h.h3.children(copy(step.question)),
        h.div.class("flow-preview-options").children(
          step.options.map((option) =>
            h.button
              .key(option.id)
              .attr("type", "button")
              .class("button")
              .on("click", FlowPreviewMessage.ClickedOption({ option: option.id }))
              .children(copy(option.label)),
          ),
        ),
      );
    case "MultiChoice":
      return h.div.children(
        h.h3.children(copy(step.question)),
        h.p.class("faint").children(`Pick ${step.min} to ${step.max}.`),
        h.div.class("flow-preview-options").children(
          step.options.map((option) =>
            h.button
              .key(option.id)
              .attr("type", "button")
              .attr("aria-pressed", ticked.includes(option.id) ? "true" : "false")
              .class("button", ticked.includes(option.id) && "selected")
              .on("click", FlowPreviewMessage.ClickedOption({ option: option.id }))
              .children(copy(option.label)),
          ),
        ),
        continueButton("Continue", ticked.length < step.min || ticked.length > step.max),
      );
    case "Scale":
      return h.div.children(
        h.h3.children(copy(step.question)),
        h.div
          .class("flow-preview-options")
          .children(
            Array.from({ length: step.points }, (_, index) => index + 1).map((value) =>
              h.button
                .key(String(value))
                .attr("type", "button")
                .class("button")
                .on("click", FlowPreviewMessage.ClickedScale({ value }))
                .children(String(value)),
            ),
          ),
        h.p.class("faint").children(`1 = ${copy(step.low)} · ${step.points} = ${copy(step.high)}`),
      );
  }
});

export const FlowPreview = FlowPreviewDef.make({
  init: ($) => ({ width: "phone", ...withRun(startRun($.props.flow)), walked: [] }),
  update: {
    PickedWidth: ($, { value }) => $.evolve({ width: value }),
    ClickedOption: ($, { option }) => {
      const step = stepOf($.props.flow, $.model.at);
      if (step === undefined) return $.model;
      if (step._tag === "MultiChoice") {
        const ticked = $.model.ticked.includes(option)
          ? $.model.ticked.filter((id) => id !== option)
          : [...$.model.ticked, option];
        return $.evolve({ ticked });
      }
      const chosen =
        step._tag === "SingleChoice" ? step.options.find(({ id }) => id === option) : undefined;
      if (chosen === undefined) return $.model;
      return $.evolve(
        withRun(advance($.props.flow, runOf($.model), { _tag: "Single", option: chosen.id })),
      );
    },
    ClickedScale: ($, { value }) =>
      $.evolve(withRun(advance($.props.flow, runOf($.model), { _tag: "Scale", value }))),
    ClickedContinue: ($) => {
      const step = stepOf($.props.flow, $.model.at);
      if (step?._tag !== "MultiChoice")
        return $.evolve(withRun(advance($.props.flow, runOf($.model), undefined)));
      const options = step.options
        .filter(({ id }) => $.model.ticked.includes(id))
        .map(({ id }) => id);
      return $.evolve(withRun(advance($.props.flow, runOf($.model), { _tag: "Multi", options })));
    },
    ClickedPay: ($) => $.evolve(withRun(advance($.props.flow, runOf($.model), undefined, true))),
    ClickedBack: ($) => $.evolve(withRun(back(runOf($.model)))),
    ClickedRestart: ($) => $.evolve({ ...withRun(startRun($.props.flow)), walked: [] }),
    ClickedRunThrough: ($) => {
      const walked = runThrough($.props.flow, Math.random);
      const end = walked.at(-1) ?? $.props.flow.first;
      return $.evolve({ at: end, answers: {}, trail: walked.slice(0, -1), ticked: [], walked });
    },
  },
  view: (h, model) => {
    const { flow } = h.props;
    // An edit can rename or drop the step the preview stands on; it then starts again.
    const step = stepOf(flow, model.at) ?? stepOf(flow, flow.first);
    return h.div.class("flow-preview").children(
      h.div.class("toolbar").children(
        Segmented(h, {
          name: "preview-width",
          label: "Width",
          value: model.width,
          segments: [
            { value: "phone", label: "Phone" },
            { value: "desktop", label: "Desktop" },
          ],
          onPick: (value) => FlowPreviewMessage.PickedWidth({ value }),
        }),
        h.button
          .attr("type", "button")
          .class("button", "small")
          .disabled(model.trail.length === 0)
          .on("click", FlowPreviewMessage.ClickedBack())
          .children("Back"),
        h.button
          .attr("type", "button")
          .class("button", "small")
          .on("click", FlowPreviewMessage.ClickedRestart())
          .children("Restart"),
        h.button
          .attr("type", "button")
          .class("button", "small")
          .attr("title", "Answers at random from the first step to the end of a path")
          .on("click", FlowPreviewMessage.ClickedRunThrough())
          .children("Run through"),
      ),
      h.div
        .class("flow-preview-frame", `at-${model.width}`)
        .attr("aria-label", `Preview at ${model.width} width`)
        .children(
          step === undefined
            ? h.p.class("faint").children(`No step is called ${flow.first}.`)
            : h.div.children(
                h.span.class("cell-sub", "mono").children(`${step._tag} · ${step.id}`),
                stepBody(h, step, model.ticked),
              ),
        ),
      model.walked.length > 0 &&
        h.p
          .class("faint", "mono", "flow-preview-path")
          .children(`Run through: ${model.walked.join(" → ")}`),
      h.p
        .class("field-hint")
        .children(
          "A structural preview of the draft: the words and the ways on, not the site's look. The public page is the landing renderer.",
        ),
    );
  },
});
