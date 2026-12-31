import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { pageTitle } from "../ui/page-title.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { ListJourneys } from "./journeys-api.ts";
import { unitNoun } from "./journey-view.ts";

export const JourneysPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const JourneysPageDef = Html.component({
  name: "JourneysPage",
  props: Schema.Struct({}),
  model: Schema.Struct({}),
  message: JourneysPageMessage,
  queries: { list: { query: ListJourneys, args: () => ({}) } },
});

const draftHref = AdminRoute.print(AdminRoute.JourneyDraft({ search: { range: "90" } }));

export const JourneysPage = JourneysPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const list = h.queries.list;
    const head = h.header
      .class("page-head")
      .children(
        h.div.children(
          pageTitle(h).children("Journeys"),
          h.p.children(
            "A journey is one file in packages/contracts/journeys: the steps of a funnel, how " +
              "they are joined, and the surveys asked on a step or on the way out. A new one is a " +
              "new file and a merge.",
          ),
        ),
        h.a.class("button").attr("href", draftHref).children("Try a draft"),
      );
    if (AsyncResult.isFailure(list)) {
      return h.div.children(
        head,
        ErrorState(h, {
          status: failedStatus(list),
          what: "the journeys",
          onRetry: JourneysPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        }),
      );
    }
    if (!AsyncResult.isSuccess(list)) return LoadingBlock(h, "Loading journeys");
    const journeys = list.value.journeys;
    const table =
      journeys.length === 0
        ? EmptyState(h, { icon: "chart", boxed: true, title: "No journeys yet" })
        : h.div.class("card").children(
            h.div.class("scroll-x").children(
              h.table.class("data", "journey-list").children(
                h.thead.children(
                  h.tr.children(
                    h.th.attr("scope", "col").children("Journey"),
                    h.th.attr("scope", "col").children("Steps"),
                    h.th.attr("scope", "col").class("optional").children("Counted"),
                    h.th.attr("scope", "col").class("num").children("Surveys"),
                  ),
                ),
                h.tbody.children(
                  journeys.map((journey) => {
                    const href = AdminRoute.print(
                      AdminRoute.Journey({ params: { id: journey.id }, search: { range: "90" } }),
                    );
                    return h.tr
                      .key(journey.id)
                      .children(
                        h.th
                          .attr("scope", "row")
                          .children(
                            h.a.attr("href", href).children(journey.title),
                            h.div
                              .class("faint", "mono")
                              .children(`${journey.id} · v${journey.version}`),
                          ),
                        h.td.children(journey.steps.map(({ label }) => label).join(" → ")),
                        h.td
                          .class("optional")
                          .children(`${unitNoun(journey)}, within ${journey.window}`),
                        h.td.class("num").children(String(journey.surveys?.length ?? 0)),
                      );
                  }),
                ),
              ),
            ),
          );
    return h.div.children(head, PageSection(h, { title: "In the catalog", children: [table] }));
  },
});
