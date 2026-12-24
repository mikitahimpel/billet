import { UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { SplitBar } from "../ui/chart.ts";
import { EmptyState, ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { relativeTime } from "../ui/time.ts";
import { FlagEditor } from "./flag-editor.ts";
import { FlagHistoryList } from "./flag-history.ts";
import { splitShares, stateOf } from "./flag-list.ts";
import type { FlagItem } from "@billet/contracts-admin-api/experiments";
import { FlagHistory, ListFlags, ReloadPanel } from "./flags-api.ts";
import { toneOf } from "./flags-page.ts";
import { pageTitle } from "../ui/page-title.ts";
import { type FlagConfig } from "@billet/contracts-domain/flag-config";

export const FlagPageMessage = UiSchema.TaggedEnum({ ClickedRetry: {} });

const FlagPageDef = Html.component({
  name: "FlagPage",
  props: Schema.Struct({ flagKey: ExperimentKey, now: Schema.Number }),
  model: Schema.Struct({}),
  message: FlagPageMessage,
  queries: {
    flags: { query: ListFlags, args: () => ({}) },
    history: { query: FlagHistory, args: ({ props }) => ({ key: props.flagKey }) },
  },
});

const summaryRow = FlagPageDef.fragment((h, label: string, value: string, mono: boolean) =>
  h.div.children(h.dt.children(label), h.dd.class(mono && "mono").children(value)),
);

const targetingText = (config: FlagConfig): ReadonlyArray<string> => {
  const { minAppVersion, maxAppVersion, ageBands, pairedSince, pairIds } = config.targeting;
  return [
    minAppVersion !== undefined && `from ${minAppVersion}`,
    maxAppVersion !== undefined && `up to ${maxAppVersion}`,
    ageBands !== undefined && `ages ${ageBands.join(", ")}`,
    pairedSince !== undefined && `paired since ${pairedSince}`,
    pairIds !== undefined && `${pairIds.length} pair ids`,
  ].filter((line): line is string => line !== false);
};

const liveSummary = FlagPageDef.fragment((h, item: FlagItem) => {
  const shares = splitShares(item.config.weights);
  const targeting = targetingText(item.config);
  return h.aside
    .class("card", "live")
    .attr("aria-label", "Live configuration")
    .children(
      h.header.class("card-head").children(h.div.children(h.h2.children("Live now"))),
      h.div.class("card-body").children(
        h.div.class("split-legend").children(
          SplitBar(h, {
            label: item.variants
              .map((variant) => `${variant} ${Math.round((shares[variant] ?? 0) * 100)}%`)
              .join(", "),
            shares: item.variants.map((variant) => shares[variant] ?? 0),
          }),
          h.ul.children(
            item.variants.map((variant, index) =>
              h.li
                .key(variant)
                .children(
                  h.i.class(`p${index % 4}`).attr("aria-hidden", "true"),
                  h.span.class("mono").children(variant),
                  variant === item.config.default && h.span.class("faint").children("default"),
                  h.span.class("num").children(`${Math.round((shares[variant] ?? 0) * 100)}%`),
                ),
            ),
          ),
        ),
        h.dl.children(
          summaryRow(h, "Status", item.config.killed ? "killed" : item.config.status, false),
          summaryRow(h, "Exposure", `${item.config.exposure}%`, false),
          summaryRow(
            h,
            "Targeting",
            targeting.length === 0 ? "Everyone" : targeting.join(" · "),
            false,
          ),
          summaryRow(h, "Version", item.version === 0 ? "Never saved" : `v${item.version}`, false),
          item.updatedAt !== null &&
            summaryRow(
              h,
              "Changed",
              `${relativeTime(item.updatedAt, h.props.now)} by ${item.updatedBy ?? "unknown"}`,
              false,
            ),
        ),
      ),
    );
});

const pageHead = FlagPageDef.fragment((h, item: FlagItem) => {
  const state = stateOf(item.config);
  return h.header.class("page-head").children(
    h.div.children(
      pageTitle(h).children(
        h.span.class("mono").children(item.key),
        Badge(h, { tone: toneOf(state.tone), text: state.text, dot: state.tone !== "muted" }),
        Badge(h, {
          tone: "neutral",
          text: `${item.kind} · ${item.variants.length} variants`,
        }).class("outline"),
      ),
      item.config.description !== "" && h.p.children(item.config.description),
    ),
    item.kind === "experiment" &&
      h.div.class("actions").children(
        h.a
          .class("button")
          .attr("href", AdminRoute.print(AdminRoute.Experiment({ params: { key: item.key } })))
          .children("Results"),
      ),
  );
});

export const FlagPage = FlagPageDef.make({
  init: () => ({}),
  update: { ClickedRetry: ($) => $.run(ReloadPanel.make()) },
  view: (h) => {
    const { flags, history } = h.queries;
    const retrying = h.isRunning(ReloadPanel);
    if (AsyncResult.isFailure(flags)) {
      return ErrorState(h, {
        status: failedStatus(flags),
        what: "the flag",
        onRetry: FlagPageMessage.ClickedRetry(),
        retrying,
      });
    }
    if (!AsyncResult.isSuccess(flags)) {
      return h.div
        .class("flag-layout")
        .children(LoadingBlock(h, "Loading the flag"), LoadingBlock(h, "Loading the flag"));
    }
    const item = flags.value.find((candidate) => candidate.key === h.props.flagKey);
    if (item === undefined) {
      return EmptyState(h, {
        icon: "flag",
        boxed: true,
        title: `No flag named ${h.props.flagKey}`,
        body: "It may have been removed from the code's registry.",
        actions: [
          h.a
            .class("button")
            .attr("href", AdminRoute.print(AdminRoute.Flags()))
            .children("All flags"),
        ],
      });
    }
    return h.div.children(
      pageHead(h, item),
      h.div
        .class("flag-layout")
        .children(
          FlagEditor(h, { key: item.key, props: { item, now: h.props.now } }),
          liveSummary(h, item),
        ),
      h.section
        .class("history-section")
        .attr("aria-label", "Change history")
        .children(
          h.header.children(
            h.h2.children("History"),
            h.p.class("muted").children("Newest first, with who made each change."),
          ),
          AsyncResult.isSuccess(history)
            ? FlagHistoryList(h, { changes: history.value, now: h.props.now })
            : AsyncResult.isFailure(history)
              ? ErrorState(h, {
                  status: failedStatus(history),
                  what: "the history",
                  onRetry: FlagPageMessage.ClickedRetry(),
                  retrying,
                })
              : LoadingBlock(h, "Loading the history"),
        ),
    );
  },
});
