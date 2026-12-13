import { Command, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Effect, Schema } from "effect";
import { AsyncResult } from "effect/reactivity";
import { ReloadPanel } from "../flags/flags-api.ts";
import { StatGrid, StatTile } from "../ui/chart.ts";
import { Dialog } from "../ui/dialog.ts";
import { Banner, Field } from "../ui/field.ts";
import { formatMoment, formatNumber } from "../ui/format.ts";
import { RecordTable } from "../ui/record-table.ts";
import { column } from "../ui/records.ts";
import { PageSection } from "../ui/section.ts";
import { ErrorState, failedStatus, LoadingBlock } from "../ui/states.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import { IssuedReviewCode, type ReviewStatus } from "@billet/contracts-admin-api/review";
import { AdminClient } from "../ui/admin-client.ts";
import {
  ActionOutcome,
  GetReview,
  IssueOutcome,
  postIssue,
  postReviewAction,
  ReviewTag,
} from "./review-api.ts";
import {
  changeRow,
  checkDays,
  codeRow,
  DEFAULT_CODE_DAYS,
  liveCode,
  MAX_CODE_DAYS,
} from "./review-rows.ts";
import { pageTitle } from "../ui/page-title.ts";

/** What waits for a confirmation. A new code asks only when it would end a live one. */
export const ReviewStep = Schema.Literals(["issue", "revoke", "wipe"]);
export type ReviewStep = typeof ReviewStep.Type;

export const ReviewPageMessage = UiSchema.TaggedEnum({
  UpdatedDays: { value: Schema.String },
  SubmittedIssue: { replacesLive: Schema.Boolean },
  ClickedRevoke: {},
  ClickedWipe: {},
  ClickedCancel: {},
  ClickedConfirm: {},
  CompletedIssue: { outcome: IssueOutcome },
  CompletedAction: { action: Schema.Literals(["revoke", "wipe"]), outcome: ActionOutcome },
  ClickedCopy: {},
  CompletedCopy: { copied: Schema.Boolean },
  ClickedHideCode: {},
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
  ClickedRetry: {},
});

export class IssueReviewCode extends Command.Service<IssueReviewCode>()("admin/IssueReviewCode", {
  args: { days: Schema.Int },
  success: ReviewPageMessage,
  mode: "switch",
  invalidates: () => [ReviewTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ days }) =>
        postIssue(days).pipe(
          Effect.map((outcome) => ReviewPageMessage.CompletedIssue({ outcome })),
          Effect.provideService(AdminClient, admin),
        );
    }),
  );
}

export class RunReviewAction extends Command.Service<RunReviewAction>()("admin/RunReviewAction", {
  args: { action: Schema.Literals(["revoke", "wipe"]) },
  success: ReviewPageMessage,
  mode: "switch",
  invalidates: () => [ReviewTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ action }) =>
        postReviewAction(action).pipe(
          Effect.map((outcome) => ReviewPageMessage.CompletedAction({ action, outcome })),
          Effect.provideService(AdminClient, admin),
        );
    }),
  );
}

const CopyCode = Command.make("CopyReviewCode", { args: { code: Schema.String } }, ({ code }) =>
  Effect.tryPromise(() => navigator.clipboard.writeText(code)).pipe(
    Effect.as(ReviewPageMessage.CompletedCopy({ copied: true })),
    Effect.orElseSucceed(() => ReviewPageMessage.CompletedCopy({ copied: false })),
  ),
);

const ToastTimer = Command.make("ReviewToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(ReviewPageMessage.ExpiredToast({ id })),
);

const ReviewPageDef = Html.component({
  name: "ReviewPage",
  props: Schema.Struct({ now: Schema.Number }),
  model: Schema.Struct({
    days: Schema.String,
    /** Why the days box can't be sent, after a try. */
    problem: Schema.NullOr(Schema.String),
    /** The code the last issue made, shown until hidden: the Worker never sends it again. */
    issued: Schema.NullOr(IssuedReviewCode),
    confirming: Schema.NullOr(ReviewStep),
    /** The days the pending "issue" confirmation will send. */
    pendingDays: Schema.NullOr(Schema.Int),
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: ReviewPageMessage,
  queries: { review: { query: GetReview, args: () => ({}) } },
});

const HTTP_FORBIDDEN = 403;
const HTTP_UNAVAILABLE = 503;

/** Why an action failed, from the status: nothing changed on the Worker's side in any case. */
const failureText = (status: number): string => {
  if (status === 0) return "The Worker did not answer; check the connection. Nothing changed.";
  if (status === HTTP_FORBIDDEN) {
    return "Cloudflare Access refused it; the sign-in may have expired. Reload to sign in again.";
  }
  if (status === HTTP_UNAVAILABLE) {
    return "The server couldn't reach its data (D1 may be down). Try again in a minute.";
  }
  return `The Worker answered ${status}. Nothing changed; try again.`;
};

const CONFIRMS: Readonly<
  Record<ReviewStep, { readonly title: string; readonly body: string; readonly confirm: string }>
> = {
  issue: {
    title: "Make a new review code?",
    body: "The live code stops working at once; App Review needs the new one in its notes.",
    confirm: "Make a new code",
  },
  revoke: {
    title: "Revoke the review code?",
    body: "The code stops working at once. The pair stays until you wipe it.",
    confirm: "Revoke",
  },
  wipe: {
    title: "Wipe the review pair?",
    body: "Ends the pair: its room, notes, photos and cat are deleted. The code stays as it is.",
    confirm: "Wipe",
  },
};

const DONE: Readonly<Record<"revoke" | "wipe", string>> = {
  revoke: "Review code revoked.",
  wipe: "Review pair wiped.",
};

const CODE_COLUMNS = [
  column("Code"),
  column("Made"),
  column("By", { optional: true }),
  column("Expires"),
  column("Claims", { numeric: true }),
  column("Last claimed", { optional: true }),
];
const MADE_COLUMN = 1;

const CHANGE_COLUMNS = [
  column("When"),
  column("Action"),
  column("Code"),
  column("By", { optional: true }),
];

const pageHead = ReviewPageDef.fragment((h) =>
  h.header
    .class("page-head")
    .children(
      h.div.children(
        pageTitle(h).children("App Review"),
        h.p.children(
          "The reviewer's pair (docs/app-review.md): a long code that pairs whoever types it with the review partner. Each claim resets the pair.",
        ),
      ),
    ),
);

const stats = ReviewPageDef.fragment((h, answer: ReviewStatus) => {
  const live = liveCode(answer.codes);
  return StatGrid(h)
    .class("fitted")
    .children(
      StatTile(h, {
        label: "Code",
        value: live === undefined ? "none live" : `…${live.lastFour}`,
        hint:
          live === undefined
            ? "make one before submitting"
            : `until ${formatMoment(live.expiresAt)}`,
      }),
      StatTile(h, {
        label: "Claims",
        value: formatNumber(live?.claims ?? 0),
        hint: live?.lastClaimedAt == null ? "never" : `last ${formatMoment(live.lastClaimedAt)}`,
      }),
      StatTile(h, {
        label: "Pair",
        value: answer.pairId === null ? "empty" : "paired",
        ...(answer.pairId === null ? {} : { hint: answer.pairId }),
      }),
    );
});

const issuedBanner = ReviewPageDef.fragment((h, issued: IssuedReviewCode) =>
  Banner(h, {
    tone: "good",
    children: [
      h.strong.children(`New code, valid until ${formatMoment(issued.expiresAt)}`),
      h.p.children(
        "Copy it into the App Review notes now; it is not shown again. Earlier codes are revoked.",
      ),
      h.div
        .class("issued-code")
        .children(
          h.code.class("mono").children(issued.code),
          h.button
            .attr("type", "button")
            .class("button", "small")
            .on("click", ReviewPageMessage.ClickedCopy())
            .children("Copy"),
          h.button
            .attr("type", "button")
            .class("button", "small", "ghost")
            .on("click", ReviewPageMessage.ClickedHideCode())
            .children("Hide"),
        ),
    ],
  }),
);

const actions = ReviewPageDef.fragment(
  (h, model: { readonly days: string; readonly problem: string | null }, live: boolean) => {
    const busy = h.isRunning(IssueReviewCode) || h.isRunning(RunReviewAction);
    return h.form
      .class("card", "card-body", "review-actions")
      .attr("novalidate", "")
      .attr("aria-label", "Review code actions")
      .on("submit", ReviewPageMessage.SubmittedIssue({ replacesLive: live }))
      .children(
        Field(h, {
          label: "Days",
          hint: `How long the new code works, 1 to ${MAX_CODE_DAYS}.`,
          problem: model.problem ?? undefined,
          children: [
            h.input
              .class("input", "days")
              .attr("type", "number")
              .attr("inputmode", "numeric")
              .attr("min", "1")
              .attr("max", String(MAX_CODE_DAYS))
              .attr("aria-invalid", model.problem === null ? "false" : "true")
              .value(model.days)
              .on("input", ({ value }) => ReviewPageMessage.UpdatedDays({ value })),
          ],
        }),
        h.div.class("actions").children(
          h.button
            .attr("type", "submit")
            .class("button", "primary")
            .disabled(busy)
            .children(
              h.isRunning(IssueReviewCode) && h.span.class("spinner").attr("aria-hidden", "true"),
              "New code",
            ),
          h.button
            .attr("type", "button")
            .class("button")
            .disabled(busy)
            .on("click", ReviewPageMessage.ClickedRevoke())
            .children("Revoke"),
          h.button
            .attr("type", "button")
            .class("button", "danger")
            .disabled(busy)
            .on("click", ReviewPageMessage.ClickedWipe())
            .children("Wipe the pair"),
        ),
      );
  },
);

const confirmDialog = ReviewPageDef.fragment((h, step: ReviewStep | null) => {
  const copy = step === null ? null : CONFIRMS[step];
  const busy = h.isRunning(IssueReviewCode) || h.isRunning(RunReviewAction);
  return Dialog(h, {
    open: step !== null,
    title: copy?.title ?? "",
    description: copy?.body ?? "",
    onCancel: ReviewPageMessage.ClickedCancel(),
    body: [],
    footer: [
      h.button
        .attr("type", "button")
        .class("button")
        .on("click", ReviewPageMessage.ClickedCancel())
        .children("Cancel"),
      copy !== null &&
        h.button
          .attr("type", "button")
          .class("button", step === "issue" ? "primary" : "danger")
          .disabled(busy)
          .on("click", ReviewPageMessage.ClickedConfirm())
          .children(busy && h.span.class("spinner").attr("aria-hidden", "true"), copy.confirm),
    ],
  });
});

const issueToast = (outcome: IssueOutcome, id: number): Toast | null => {
  switch (outcome._tag) {
    case "Issued":
      return null;
    case "Refused":
      return { id, tone: "bad", title: "Couldn't make a code", detail: outcome.message };
    case "Failed":
      return {
        id,
        tone: "bad",
        title: "Couldn't make a code",
        detail: failureText(outcome.status),
      };
  }
};

const actionToast = (action: "revoke" | "wipe", outcome: ActionOutcome, id: number): Toast => {
  switch (outcome._tag) {
    case "Done":
      return { id, tone: "good", title: DONE[action], detail: "" };
    case "Failed":
      return {
        id,
        tone: "bad",
        title: action === "revoke" ? "Couldn't revoke the code" : "Couldn't wipe the pair",
        detail: failureText(outcome.status),
      };
  }
};

/** The App Review pair: make, revoke and wipe, each confirmed when it ends something. */
export const ReviewPage = ReviewPageDef.make({
  init: () => ({
    days: DEFAULT_CODE_DAYS,
    problem: null,
    issued: null,
    confirming: null,
    pendingDays: null,
    toast: null,
    toastCount: 0,
  }),
  update: {
    UpdatedDays: ($, { value }) => $.evolve({ days: value, problem: null }),
    SubmittedIssue: ($, { replacesLive }) => {
      const checked = checkDays($.model.days);
      if (checked._tag === "Invalid") return $.evolve({ problem: checked.problem });
      if (replacesLive) return $.evolve({ confirming: "issue", pendingDays: checked.days });
      return $.run(IssueReviewCode.make({ days: checked.days }));
    },
    ClickedRevoke: ($) => $.evolve({ confirming: "revoke" }),
    ClickedWipe: ($) => $.evolve({ confirming: "wipe" }),
    ClickedCancel: ($) => $.evolve({ confirming: null, pendingDays: null }),
    ClickedConfirm: ($) => {
      const { confirming, pendingDays } = $.model;
      if (confirming === null) return $.model;
      if (confirming === "issue") {
        return pendingDays === null ? $.model : $.run(IssueReviewCode.make({ days: pendingDays }));
      }
      return $.run(RunReviewAction.make({ action: confirming }));
    },
    CompletedIssue: ($, { outcome }) => {
      const id = $.model.toastCount + 1;
      const toast = issueToast(outcome, id);
      const settled = $.evolve({
        confirming: null,
        pendingDays: null,
        issued: outcome._tag === "Issued" ? outcome.code : $.model.issued,
        toast: toast ?? $.model.toast,
        toastCount: id,
      });
      return toast === null ? settled : settled.run(ToastTimer.make({ id }));
    },
    CompletedAction: ($, { action, outcome }) => {
      const id = $.model.toastCount + 1;
      return $.evolve({
        confirming: null,
        toastCount: id,
        toast: actionToast(action, outcome, id),
      }).run(ToastTimer.make({ id }));
    },
    ClickedCopy: ($) =>
      $.model.issued === null ? $.model : $.run(CopyCode.make({ code: $.model.issued.code })),
    CompletedCopy: ($, { copied }) => {
      const id = $.model.toastCount + 1;
      const toast: Toast = copied
        ? { id, tone: "good", title: "Code copied", detail: "" }
        : { id, tone: "bad", title: "Couldn't copy", detail: "Select the code and copy it." };
      return $.evolve({ toast, toastCount: id }).run(ToastTimer.make({ id }));
    },
    ClickedHideCode: ($) => $.evolve({ issued: null }),
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
    ClickedRetry: ($) => $.run(ReloadPanel.make()),
  },
  view: (h, model) => {
    const { review } = h.queries;
    const { now } = h.props;
    if (AsyncResult.isFailure(review)) {
      return h.div.children(
        pageHead(h),
        ErrorState(h, {
          status: failedStatus(review),
          what: "the review pair",
          onRetry: ReviewPageMessage.ClickedRetry(),
          retrying: h.isRunning(ReloadPanel),
        }),
      );
    }
    if (!AsyncResult.isSuccess(review)) {
      return h.div.children(
        pageHead(h),
        h.div
          .class("stack")
          .children(LoadingBlock(h, "Loading the review pair"), LoadingBlock(h, "Loading codes")),
      );
    }
    const answer = review.value;
    return h.div.children(
      pageHead(h),
      stats(h, answer),
      model.issued !== null && issuedBanner(h, model.issued),
      actions(h, model, liveCode(answer.codes) !== undefined),
      PageSection(h, {
        title: "Codes",
        description: "Only the last four symbols are kept for display.",
        children: [
          RecordTable(h, {
            key: "codes",
            props: {
              caption: "Review codes",
              noun: "codes",
              columns: CODE_COLUMNS,
              rows: answer.codes.map(codeRow),
              now,
              sortColumn: MADE_COLUMN,
              sortDirection: "descending",
              placeholder: "Search code or person",
              filter: null,
              emptyTitle: "No codes yet",
              emptyBody: "Make one with New code.",
            },
          }),
        ],
      }),
      PageSection(h, {
        title: "Changes",
        description: "Every action here, with who took it.",
        children: [
          RecordTable(h, {
            key: "changes",
            props: {
              caption: "Review changes",
              noun: "changes",
              columns: CHANGE_COLUMNS,
              rows: answer.changes.map(changeRow),
              now,
              sortColumn: 0,
              sortDirection: "descending",
              placeholder: "Search action or person",
              filter: null,
              emptyTitle: "Nothing changed yet",
              emptyBody: null,
            },
          }),
        ],
      }),
      confirmDialog(h, model.confirming),
      ToastRegion(h, { toast: model.toast, onDismiss: ReviewPageMessage.ClickedDismissToast() }),
    );
  },
});
