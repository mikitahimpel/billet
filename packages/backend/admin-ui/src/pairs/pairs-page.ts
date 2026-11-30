import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Option, Schema } from "effect";
import { AdminRoute } from "../routes.ts";
import { EmptyState } from "../ui/states.ts";
import { PairDetail } from "./pair-detail.ts";
import { pageTitle } from "../ui/page-title.ts";

export const PairsPageMessage = UiSchema.TaggedEnum({
  UpdatedDraft: { value: Schema.String },
  SubmittedLookup: {},
});

const PairsPageDef = Html.component({
  name: "PairsPage",
  props: Schema.Struct({ pairId: Schema.NullOr(PairId), now: Schema.Number }),
  /** `problem`: why the last lookup wasn't sent, until the box changes. */
  model: Schema.Struct({ draft: Schema.String, problem: Schema.NullOr(Schema.String) }),
  message: PairsPageMessage,
});

/** One pair by its id. There is no search by person, by design: the box takes an id only. */
export const PairsPage = PairsPageDef.make({
  init: ($) => ({ draft: $.props.pairId ?? "", problem: null }),
  update: {
    UpdatedDraft: ($, { value }) => $.evolve({ draft: value, problem: null }),
    SubmittedLookup: ($) => {
      const pairId = Schema.decodeOption(PairId)($.model.draft.trim());
      if (Option.isNone(pairId)) {
        return $.evolve({ problem: "Enter a pair id: spaces alone aren't one." });
      }
      const route = AdminRoute.Pair({ params: { pairId: pairId.value } });
      return $.run(Router.push(AdminRoute, route).pipe(Command.asNoop));
    },
  },
  view: (h, { draft, problem }) => {
    const { pairId, now } = h.props;
    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Pairs"),
            h.p.children("One pair by its id. There is no search by person, by design."),
          ),
        ),
      h.form
        .class("lookup")
        .attr("role", "search")
        .attr("novalidate", "")
        .on("submit", PairsPageMessage.SubmittedLookup())
        .children(
          h.input
            .class("input", "mono")
            .attr("type", "search")
            .attr("aria-label", "Pair id")
            .attr("placeholder", "Pair id")
            .attr("autocomplete", "off")
            .attr("spellcheck", "false")
            .attr("aria-invalid", problem === null ? "false" : "true")
            .attr("aria-describedby", problem === null ? undefined : "pair-lookup-problem")
            .value(draft)
            .on("input", ({ value }) => PairsPageMessage.UpdatedDraft({ value })),
          h.button.attr("type", "submit").class("button", "primary").children("Look up"),
          problem !== null &&
            h.span
              .class("field-problem")
              .attr("id", "pair-lookup-problem")
              .attr("role", "alert")
              .children(problem),
        ),
      pairId === null
        ? EmptyState(h, {
            icon: "search",
            boxed: true,
            title: "Enter a pair id",
            body: "You'll see its assignments, overrides, the decision for every flag, and its event counts.",
          })
        : PairDetail(h, { key: pairId, props: { pairId, now } }),
    );
  },
});
