import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { StatGrid, StatTile } from "../ui/chart.ts";
import { formatNumber } from "../ui/format.ts";
import { Icon } from "../ui/icons.ts";
import { pageTitle } from "../ui/page-title.ts";
import { PageSection } from "../ui/section.ts";
import { EmptyState, ErrorState, failedStatus } from "../ui/states.ts";
import { SkeletonRows, TableFrame } from "../ui/table.ts";
import { exactTime, relativeTime } from "../ui/time.ts";
import type { FlowSummary } from "@billet/contracts-admin-api/flows";
import { ListFlows } from "./flows-api.ts";
import { flowState, liveText } from "./flows-list.ts";

export const WebFlowsPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const WebFlowsPageDef = Html.component({
  name: "WebFlowsPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({}),
  message: WebFlowsPageMessage,
  queries: { flows: { query: ListFlows, args: () => ({}) } },
});

const COLUMNS = ["Flow", "Live", "Published", "Draft", "Changed"] as const;
const OPTIONAL: ReadonlySet<string> = new Set(["Published", "Changed"]);

const stateBadge = WebFlowsPageDef.fragment((h, flow: FlowSummary) => {
  switch (flowState(flow.live)) {
    case "draft-only":
      return Badge(h, { tone: "neutral", text: "not live" }).class("outline");
    case "split":
      return Badge(h, { tone: "info", text: liveText(flow.live), dot: true });
    case "live":
      return Badge(h, { tone: "good", text: liveText(flow.live), dot: true });
  }
});

const flowRow = WebFlowsPageDef.fragment((h, flow: FlowSummary) =>
  h.tr
    .key(flow.slug)
    .class("linked")
    .children(
      h.td.children(
        h.a
          .class("row-link")
          .attr(
            "href",
            AdminRoute.print(AdminRoute.WebFlow({ params: { slug: flow.slug }, search: {} })),
          )
          .children(flow.title),
        h.span.class("cell-sub", "mono").children(flow.slug),
      ),
      h.td.children(stateBadge(h, flow)),
      h.td.class("num", "optional").children(flow.latest === 0 ? "—" : `v${flow.latest}`),
      h.td.children(
        flow.hasDraft
          ? Badge(h, { tone: "warn", text: `v${flow.latest + 1} draft` })
          : h.span.class("faint").children("—"),
      ),
      h.td
        .class("optional")
        .children(
          h.span
            .attr("title", exactTime(flow.updatedAt))
            .children(relativeTime(flow.updatedAt, h.props.now)),
          h.span.class("cell-sub").children(`by ${flow.updatedBy}`),
        ),
    ),
);

export const WebFlowsPage = WebFlowsPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const result = h.queries.flows;
    const flows = AsyncResult.isSuccess(result) ? result.value : [];
    const head = h.thead.children(
      h.tr.children(
        COLUMNS.map((label) =>
          h.th
            .key(label)
            .attr("scope", "col")
            .class(OPTIONAL.has(label) && "optional")
            .children(label),
        ),
      ),
    );

    const table = () => {
      if (AsyncResult.isFailure(result)) {
        return ErrorState(h, {
          what: "the web flows",
          status: failedStatus(result),
          onRetry: WebFlowsPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        });
      }
      if (!AsyncResult.isSuccess(result)) {
        return TableFrame(h).children(
          h.table
            .class("data")
            .attr("aria-busy", "true")
            .children(
              h.caption.class("visually-hidden").children("Loading the web flows"),
              head,
              SkeletonRows(h, COLUMNS.length),
            ),
        );
      }
      if (flows.length === 0) {
        return EmptyState(h, {
          icon: "inbox",
          boxed: true,
          title: "No web flows yet",
          body: "Create one from the couples quiz and edit it from there.",
          actions: [
            h.a
              .class("button", "primary")
              .attr("href", AdminRoute.print(AdminRoute.WebFlowNew()))
              .children("New flow"),
          ],
        });
      }
      return TableFrame(h).children(
        h.table
          .class("data")
          .children(
            h.caption.class("visually-hidden").children("Web flows, by slug"),
            head,
            h.tbody.children(flows.map((flow) => flowRow(h, flow))),
          ),
      );
    };

    return h.div.children(
      h.header
        .class("page-head")
        .children(
          h.div.children(
            pageTitle(h).children("Web flows"),
            h.p.children(
              "The quizzes on the website that end in the Plus paywall. Visitors see only a published version, and only while the web-flows flag is on for everyone.",
            ),
          ),
          h.div
            .class("actions")
            .children(
              h.a
                .class("button", "primary")
                .attr("href", AdminRoute.print(AdminRoute.WebFlowNew()))
                .children(Icon(h, "plus"), "New flow"),
            ),
        ),
      AsyncResult.isSuccess(result) &&
        StatGrid(h)
          .class("fitted")
          .children(
            StatTile(h, { label: "Flows", value: formatNumber(flows.length, 0) }),
            StatTile(h, {
              label: "Live",
              value: formatNumber(flows.filter(({ live }) => live !== null).length, 0),
            }),
            StatTile(h, {
              label: "With a draft",
              value: formatNumber(flows.filter(({ hasDraft }) => hasDraft).length, 0),
            }),
          ),
      PageSection(h, {
        title: "Flows",
        description: "A row opens the flow's editor, its versions and its step counts.",
        children: [table()],
      }),
    );
  },
});
