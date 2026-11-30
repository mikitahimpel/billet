import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Option, Schema } from "effect";
import { AdminRoute } from "../routes.ts";
import { EmptyState } from "../ui/states.ts";
import { PairDetail } from "./pair-detail.ts";

export const PairsPageMessage = UiSchema.TaggedEnum({
  UpdatedDraft: { value: Schema.String },
  SubmittedLookup: {},
});

const PairsPageDef = Html.component({
  name: "PairsPage",
  props: Schema.Struct({ pairId: Schema.NullOr(PairId), now: Schema.Number }),
  model: Schema.Struct({ draft: Schema.String }),
  message: PairsPageMessage,
});

/** One pair by its id. There is no search by person, by design: the box takes an id only. */
export const PairsPage = PairsPageDef.make({
  init: ($) => ({ draft: $.props.pairId ?? "" }),
  update: {
    UpdatedDraft: ($, { value }) => $.evolve({ draft: value }),
    SubmittedLookup: ($) => {
      const pairId = Schema.decodeOption(PairId)($.model.draft.trim());
      if (Option.isNone(pairId)) return $.model;
      const route = AdminRoute.Pair({ params: { pairId: pairId.value } });
      return $.run(Router.push(AdminRoute, route).pipe(Command.asNoop));
    },
  },
  view: (h, { draft }) => {
    const { pairId, now } = h.props;
    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            h.h1.children("Pairs"),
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
            .value(draft)
            .on("input", ({ value }) => PairsPageMessage.UpdatedDraft({ value })),
          h.button
            .attr("type", "submit")
            .class("button", "primary")
            .disabled(draft.trim() === "")
            .children("Look up"),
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
