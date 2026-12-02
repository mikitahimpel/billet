import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import couplesQuiz from "@billet/contracts-flows/couples-quiz.json" with { type: "json" };
import { Schema } from "effect";
import { pageTitle } from "../ui/page-title.ts";
import { DraftEditor } from "./draft-editor.ts";
import { flowText } from "./flow-check.ts";

/** A new flow starts as the couples quiz under a slug the owner replaces. */
const STARTING_SLUG = "new-quiz";

const startText = flowText({ ...couplesQuiz, slug: STARTING_SLUG });

const NewWebFlowPageDef = Html.component({
  name: "NewWebFlowPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({}),
  message: UiSchema.TaggedEnum({}),
});

export const NewWebFlowPage = NewWebFlowPageDef.make({
  init: () => ({}),
  update: {},
  view: (h) =>
    h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("New flow"),
            h.p.children(
              "Saved as a draft, which no visitor sees. Publish it from its page once Check finds no problems.",
            ),
          ),
        ),
      DraftEditor(h, { key: "new", props: { detail: null, start: startText } }),
    ),
});
