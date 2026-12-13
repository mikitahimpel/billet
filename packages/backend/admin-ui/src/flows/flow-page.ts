import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute, DayRange, pushHistory } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { pageTitle } from "../ui/page-title.ts";
import { DayRangePicker } from "../ui/range-picker.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import { DraftEditor } from "./draft-editor.ts";
import type { FlowStepTotals } from "@billet/contracts-admin-api/flows";
import { GetFlow, GetFlowCounts, GetFlowHistory } from "./flows-api.ts";
import { flowState, liveText } from "./flows-list.ts";
import { LivePanel } from "./live-panel.ts";
import { countText, optionsText, RESULT_EVENTS, versionsOf } from "./results-table.ts";

const FlowRoute = AdminRoute.subset(["WebFlow"]);

export const WebFlowPageMessage = UiSchema.TaggedEnum({
  PickedDays: { days: DayRange },
  ClickedRetry: {},
});

const WebFlowPageDef = Html.component({
  name: "WebFlowPage",
  props: Schema.Struct({ route: FlowRoute, now: Schema.Number }),
  model: Schema.Struct({}),
  message: WebFlowPageMessage,
  queries: {
    detail: { query: GetFlow, args: ({ props }) => ({ slug: props.route.params.slug }) },
    counts: {
      query: GetFlowCounts,
      args: ({ props }) => ({ slug: props.route.params.slug, days: props.route.search.days }),
    },
    history: { query: GetFlowHistory, args: ({ props }) => ({ slug: props.route.params.slug }) },
  },
});

const allFlows = AdminRoute.print(AdminRoute.WebFlows());

const resultsTable = WebFlowPageDef.fragment(
  (h, version: number, steps: ReadonlyArray<FlowStepTotals>) =>
    TableFrame(h).children(
      h.table.class("data", "flow-results").children(
        h.caption.children(`v${version}`),
        h.thead.children(
          h.tr.children(
            h.th.attr("scope", "col").children("Step"),
            RESULT_EVENTS.map(([event, label]) =>
              h.th.key(event).attr("scope", "col").class("num").children(label),
            ),
            h.th.attr("scope", "col").class("optional").children("Options chosen"),
          ),
        ),
        h.tbody.children(
          steps.map((totals) =>
            h.tr.key(totals.step).children(
              h.td.class("mono").children(totals.step),
              RESULT_EVENTS.map(([event]) =>
                h.td.key(event).class("num").children(countText(totals, event)),
              ),
              h.td.class("optional").children(optionsText(totals) || "—"),
            ),
          ),
        ),
      ),
    ),
);

export const WebFlowPage = WebFlowPageDef.make({
  init: () => ({}),
  update: {
    PickedDays: ($, { days }) =>
      $.run(
        Router.patchSearch(AdminRoute, $.props.route, { days }, pushHistory).pipe(Command.asNoop),
      ),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h) => {
    const { detail, counts, history } = h.queries;
    const { route, now } = h.props;
    const retrying = h.isRunning(ReloadPanel);
    const retry = WebFlowPageMessage.ClickedRetry();

    if (AsyncResult.isFailure(detail)) {
      if (failedStatus(detail) === 404) {
        return EmptyState(h, {
          icon: "inbox",
          boxed: true,
          title: "No such flow",
          body: "Pick one from the list.",
          actions: [h.a.class("button").attr("href", allFlows).children("All flows")],
        });
      }
      return ErrorState(h, {
        what: "the flow",
        status: failedStatus(detail),
        onRetry: retry,
        retrying,
      });
    }
    if (!AsyncResult.isSuccess(detail)) return LoadingBlock(h, "Loading the flow");
    const { flow } = detail.value;

    const head = h.header
      .class("page-head")
      .children(
        h.div.children(
          pageTitle(h).children(
            flow.title,
            h.span.class("mono", "faint").children(flow.slug),
            flowState(flow.live) === "draft-only"
              ? Badge(h, { tone: "neutral", text: "not live" }).class("outline")
              : Badge(h, { tone: "good", text: liveText(flow.live), dot: true }),
          ),
          h.p.children(
            `Created by ${flow.createdBy} ${relativeTime(flow.createdAt, now)}. Its page on the site is /quiz/${flow.slug}/.`,
          ),
        ),
      );

    const results = (() => {
      if (AsyncResult.isFailure(counts)) {
        return ErrorState(h, {
          what: "the counts",
          status: failedStatus(counts),
          onRetry: retry,
          retrying,
        });
      }
      if (!AsyncResult.isSuccess(counts)) return LoadingBlock(h, "Loading the counts");
      if (counts.value.steps.length === 0) {
        return EmptyState(h, {
          icon: "inbox",
          boxed: true,
          title: "No visitors in this range",
          body: "Counts start once a published version is live and the web-flows flag is on.",
        });
      }
      return h.div.children(
        versionsOf(counts.value.steps).map((version) =>
          h.div.key(String(version)).children(
            resultsTable(
              h,
              version,
              counts.value.steps.filter((totals) => totals.version === version),
            ),
          ),
        ),
      );
    })();

    const changes = (() => {
      if (AsyncResult.isFailure(history)) {
        return ErrorState(h, {
          what: "the history",
          status: failedStatus(history),
          onRetry: retry,
          retrying,
        });
      }
      if (!AsyncResult.isSuccess(history)) return LoadingBlock(h, "Loading the history");
      return TableFrame(h).children(
        h.table
          .class("data")
          .children(
            h.caption.class("visually-hidden").children("Changes to this flow, newest first"),
            h.thead.children(
              h.tr.children(
                h.th.attr("scope", "col").children("When"),
                h.th.attr("scope", "col").children("Who"),
                h.th.attr("scope", "col").children("What"),
              ),
            ),
            h.tbody.children(
              history.value.map((change) =>
                h.tr
                  .key(String(change.id))
                  .children(
                    h.td.children(
                      h.time
                        .attr("datetime", new Date(change.at).toISOString())
                        .attr("title", exactTime(change.at))
                        .children(relativeTime(change.at, now)),
                    ),
                    h.td.children(change.by),
                    h.td.children(change.action),
                  ),
              ),
            ),
          ),
      );
    })();

    return h.div.children(
      head,
      DraftEditor(h, { key: flow.slug, props: { detail: detail.value, start: "" } }),
      PageSection(h, {
        title: "Versions",
        description:
          "Published versions never change. Roll back to one, or split new visitors between several.",
        children: [LivePanel(h, { key: flow.slug, props: { detail: detail.value, now } })],
      }),
      PageSection(h, {
        title: "Results",
        description:
          "Visitors per step and event, per version. Counts under 5 read “too few”, so no one can be singled out.",
        actions: [
          DayRangePicker(h, {
            value: route.search.days,
            onPick: (days) => WebFlowPageMessage.PickedDays({ days }),
          }),
        ],
        children: [results],
      }),
      PageSection(h, {
        title: "History",
        description: "Every create, save, publish, rollback and split, newest first.",
        children: [changes],
      }),
    );
  },
});
