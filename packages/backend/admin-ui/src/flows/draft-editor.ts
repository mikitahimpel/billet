import { Command, Router, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { Effect, Schema } from "effect";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { writeFailureText } from "../ui/admin-http.ts";
import { Badge } from "../ui/badge.ts";
import { LoadLatestButton } from "../ui/conflict.ts";
import { Dialog } from "../ui/dialog.ts";
import { Banner, Card, Field } from "../ui/field.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import { checkFlowText, flowText, problemsByStep } from "./flow-check.ts";
import { FlowPreview } from "./flow-preview.ts";
import { FlowDetail, FlowProblem } from "@billet/contracts-admin-api/flows";
import { AdminClient } from "../ui/admin-client.ts";
import { createFlow, FlowsTag, FlowWriteOutcome, publishFlow, saveDraft } from "./flows-api.ts";

/** As the Worker checks it. */
const TITLE_MAX = 80;

const WriteAction = Schema.Literals(["create", "save", "publish"]);
type WriteAction = typeof WriteAction.Type;

/** Being edited (with the Worker's last word), confirming a publish, or behind someone else's
 * save. */
const EditorStage = Schema.Union([
  Schema.TaggedStruct("Editing", {
    notice: Schema.NullOr(Schema.String),
    problems: Schema.Array(FlowProblem),
  }),
  Schema.TaggedStruct("ConfirmingPublish", {}),
  Schema.TaggedStruct("Conflict", {}),
]);
type EditorStage = typeof EditorStage.Type;

export const DraftEditorMessage = UiSchema.TaggedEnum({
  UpdatedTitle: { value: Schema.String },
  UpdatedText: { value: Schema.String },
  ClickedTidy: {},
  SubmittedForm: {},
  ClickedPublish: {},
  ClickedCancelPublish: {},
  ClickedConfirmPublish: {},
  CompletedWrite: { action: WriteAction, outcome: FlowWriteOutcome },
  ClickedLoadLatest: {},
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
});

export class WriteFlow extends Command.Service<WriteFlow>()("admin/WriteFlow", {
  args: {
    action: WriteAction,
    slug: Schema.String,
    title: Schema.String,
    definition: Schema.Unknown,
    /** Ignored on create. */
    expectedRevision: Schema.Int,
  },
  success: DraftEditorMessage,
  mode: "switch",
  invalidates: () => [FlowsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ action, slug, title, definition, expectedRevision }) => {
        const write = (() => {
          switch (action) {
            case "create":
              return createFlow(title, definition);
            case "save":
              return saveDraft(slug, { title, definition, expectedRevision });
            case "publish":
              return publishFlow(slug, expectedRevision);
          }
        })();
        return write.pipe(
          Effect.map((outcome) => DraftEditorMessage.CompletedWrite({ action, outcome })),
          Effect.provideService(AdminClient, admin),
        );
      };
    }),
  );
}

const ToastTimer = Command.make("FlowToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(DraftEditorMessage.ExpiredToast({ id })),
);

const DraftEditorDef = Html.component({
  name: "DraftEditor",
  props: Schema.Struct({
    /** The flow as last loaded, or null for a new one. */
    detail: Schema.NullOr(FlowDetail),
    /** The text a new flow starts from. */
    start: Schema.String,
  }),
  /** `revision` and the saved text are what the form saves against; they follow the props only
   * through a save or "Load latest", so a reload never drops what is typed. */
  model: Schema.Struct({
    revision: Schema.NullOr(Schema.Int),
    savedTitle: Schema.String,
    savedText: Schema.String,
    title: Schema.String,
    text: Schema.String,
    stage: EditorStage,
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: DraftEditorMessage,
});

const editing: EditorStage = { _tag: "Editing", notice: null, problems: [] };

const startOf = (detail: FlowDetail | null, start: string) =>
  detail === null
    ? { revision: null, savedTitle: "", savedText: start, title: "", text: start }
    : {
        revision: detail.flow.revision,
        savedTitle: detail.flow.title,
        savedText: flowText(detail.draft.definition),
        title: detail.flow.title,
        text: flowText(detail.draft.definition),
      };

const noticeOf = (outcome: Exclude<FlowWriteOutcome, { _tag: "Done" | "Conflict" }>) => {
  switch (outcome._tag) {
    case "Exists":
      return "A flow with this slug exists already. Change `slug` in the definition.";
    case "Refused":
      return outcome.message;
    case "Problems":
      return "The Worker found problems; fix them before publishing.";
    case "Failed":
      return writeFailureText(outcome.status);
  }
};

const titleProblem = (title: string): string | undefined => {
  const trimmed = title.trim();
  if (trimmed.length === 0) return "Give the flow a title; only the admin shows it.";
  if (trimmed.length > TITLE_MAX) return `At most ${TITLE_MAX} characters.`;
  return undefined;
};

export const DraftEditor = DraftEditorDef.make({
  init: ($) => ({
    ...startOf($.props.detail, $.props.start),
    stage: editing,
    toast: null,
    toastCount: 0,
  }),
  update: {
    UpdatedTitle: ($, { value }) => $.evolve({ title: value }),
    UpdatedText: ($, { value }) => $.evolve({ text: value }),
    ClickedTidy: ($) => {
      const check = checkFlowText($.model.text);
      return check._tag === "Checked" ? $.evolve({ text: flowText(check.flow) }) : $.model;
    },
    SubmittedForm: ($) => {
      const check = checkFlowText($.model.text);
      if (check._tag === "Unreadable" || titleProblem($.model.title) !== undefined) {
        return $.model;
      }
      const isNew = $.model.revision === null;
      return $.evolve({ stage: editing }).run(
        WriteFlow.make({
          action: isNew ? "create" : "save",
          slug: check.flow.slug,
          title: $.model.title.trim(),
          definition: check.flow,
          expectedRevision: $.model.revision ?? 0,
        }),
      );
    },
    ClickedPublish: ($) => $.evolve({ stage: { _tag: "ConfirmingPublish" } }),
    ClickedCancelPublish: ($) => $.evolve({ stage: editing }),
    ClickedConfirmPublish: ($) => {
      const { detail } = $.props;
      if (detail === null || $.model.revision === null) return $.model;
      return $.run(
        WriteFlow.make({
          action: "publish",
          slug: detail.flow.slug,
          title: $.model.savedTitle,
          definition: null,
          expectedRevision: $.model.revision,
        }),
      );
    },
    CompletedWrite: ($, { action, outcome }) => {
      if (outcome._tag === "Done") {
        if (action === "create") {
          const route = AdminRoute.WebFlow({ params: { slug: outcome.flow.slug }, search: {} });
          return $.run(Router.push(AdminRoute, route).pipe(Command.asNoop));
        }
        const id = $.model.toastCount + 1;
        const title = action === "publish" ? `Published v${outcome.flow.latest}` : "Draft saved";
        return $.evolve({
          revision: outcome.flow.revision,
          savedTitle: $.model.title.trim(),
          savedText: $.model.text,
          stage: editing,
          toastCount: id,
          toast: { id, tone: "good", title, detail: outcome.flow.title },
        }).run(ToastTimer.make({ id }));
      }
      if (outcome._tag === "Conflict") {
        return $.evolve({ stage: { _tag: "Conflict" } }).run(ReloadPanel.make());
      }
      return $.evolve({
        stage: {
          _tag: "Editing",
          notice: noticeOf(outcome),
          problems: outcome._tag === "Problems" ? outcome.problems : [],
        },
      });
    },
    // Until the refetch brings the version that won, the props still hold the old one.
    ClickedLoadLatest: ($) =>
      $.props.detail?.flow.revision === $.model.revision
        ? $.model
        : $.evolve({ ...startOf($.props.detail, $.props.start), stage: editing }),
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
  },
  view: (h, model) => {
    const { detail } = h.props;
    const isNew = model.revision === null;
    const writing = h.isRunning(WriteFlow);
    const check = checkFlowText(model.text);
    const edited = model.text !== model.savedText || model.title.trim() !== model.savedTitle;
    const problems = check._tag === "Checked" ? check.problems : [];
    const groups = check._tag === "Checked" ? problemsByStep(check.flow, problems) : [];
    const slugChanged =
      detail !== null && check._tag === "Checked" && check.flow.slug !== detail.flow.slug;
    const hasDraft = detail !== null && (detail.flow.hasDraft || detail.draft.saved);
    const publishBlocked = isNew || edited || !hasDraft || problems.length > 0;
    const publishWhy = isNew
      ? "Create the flow first."
      : edited
        ? "Save the draft first; a publish takes the saved draft."
        : !hasDraft
          ? "There is no draft: every saved version is published."
          : problems.length > 0
            ? "Fix the problems listed first."
            : undefined;
    const nextVersion = (detail?.flow.latest ?? 0) + 1;
    const titleIssue = titleProblem(model.title);

    const checks = Card(h, {
      title: "Check",
      description: "The Schema and validateFlow, as the Worker runs them on save and publish.",
      children: [
        check._tag === "Unreadable"
          ? Banner(h, { tone: "bad", children: [check.message] })
          : groups.length === 0
            ? Banner(h, { tone: "good", children: ["No problems. It can be published."] })
            : h.ul
                .class("problems")
                .children(
                  groups.map((group) =>
                    h.li
                      .key(group.step ?? "flow")
                      .children(
                        h.span.class("mono").children(group.step ?? "The flow"),
                        h.ul.children(
                          group.messages.map((message) => h.li.key(message).children(message)),
                        ),
                      ),
                  ),
                ),
        slugChanged &&
          Banner(h, {
            tone: "warn",
            children: ["The slug is the flow's address and can't change; the Worker refuses it."],
          }),
      ],
    });

    const form = h.form
      .class("form")
      .attr("novalidate", "")
      .on("submit", DraftEditorMessage.SubmittedForm())
      .children(
        model.stage._tag === "Conflict" &&
          Banner(h, {
            tone: "warn",
            children: [
              h.p.children(
                "Someone else changed this flow since you opened it. Load theirs; your edits here are dropped.",
              ),
              LoadLatestButton(
                h,
                detail !== null && detail.flow.revision !== model.revision,
                DraftEditorMessage.ClickedLoadLatest(),
              ),
            ],
          }),
        model.stage._tag === "Editing" &&
          model.stage.notice !== null &&
          Banner(h, { tone: "bad", children: [model.stage.notice] }),
        Card(h, {
          title: isNew ? "New flow" : `Draft v${nextVersion}`,
          description: isNew
            ? "Starts from the couples quiz. Change `slug` to the flow's address on the site."
            : "Saved against the flow as you opened it; publishing makes the saved draft live.",
          children: [
            Field(h, {
              label: "Title",
              hint: "Only the admin shows it.",
              problem: titleIssue,
              children: [
                h.input
                  .class("input")
                  .attrs({
                    type: "text",
                    autocomplete: "off",
                    maxlength: String(TITLE_MAX),
                    "aria-invalid": titleIssue === undefined ? "false" : "true",
                  })
                  .value(model.title)
                  .on("input", ({ value }) => DraftEditorMessage.UpdatedTitle({ value })),
              ],
            }),
            Field(h, {
              label: "Definition",
              hint: "The flow as JSON (docs/web-flows.md#the-flow-definition). Copy may use {partner}.",
              problem: check._tag === "Unreadable" ? "Not a flow yet; see Check." : undefined,
              children: [
                h.textarea
                  .class("textarea", "mono", "flow-json")
                  .attrs({
                    rows: "24",
                    spellcheck: "false",
                    autocomplete: "off",
                    "aria-invalid": check._tag === "Unreadable" ? "true" : "false",
                  })
                  .value(model.text)
                  .on("input", ({ value }) => DraftEditorMessage.UpdatedText({ value })),
              ],
            }),
          ],
        }),
        h.div.class("save-bar", edited && "dirty").children(
          edited
            ? Badge(h, { tone: "warn", text: "Unsaved edits" })
            : h.span.class("faint").children(isNew ? "Not created yet" : "Saved"),
          h.div.class("actions").children(
            h.button
              .attr("type", "button")
              .class("button")
              .disabled(check._tag !== "Checked")
              .on("click", DraftEditorMessage.ClickedTidy())
              .children("Tidy JSON"),
            h.button
              .attr("type", "submit")
              .class("button", isNew && "primary")
              .disabled(writing || check._tag !== "Checked" || titleIssue !== undefined)
              .children(isNew ? "Create flow" : "Save draft"),
            !isNew &&
              h.button
                .attr("type", "button")
                .class("button", "primary")
                .attr("title", publishWhy ?? `Publish v${nextVersion} to every visitor`)
                .disabled(writing || publishBlocked)
                .on("click", DraftEditorMessage.ClickedPublish())
                .children(`Publish v${nextVersion}`),
          ),
        ),
        publishWhy !== undefined &&
          !isNew &&
          h.p.class("field-hint").children(`Publish: ${publishWhy}`),
      );

    return h.div.children(
      h.div.class("flow-workbench").children(
        h.div.children(form, checks),
        Card(h, {
          title: "Preview",
          description: "The definition as typed, saved or not.",
          children: [
            check._tag === "Checked"
              ? FlowPreview(h, { key: "preview", props: { flow: check.flow } })
              : h.p.class("faint").children("The preview shows once the definition is a flow."),
          ],
        }),
      ),
      detail !== null &&
        Dialog(h, {
          open: model.stage._tag === "ConfirmingPublish",
          title: `Publish v${nextVersion} of ${detail.flow.title}?`,
          description:
            "Every visitor gets this version from their next start; a run under way keeps its version. You can roll back to any published version.",
          onCancel: DraftEditorMessage.ClickedCancelPublish(),
          body: [
            h.p.children(
              detail.flow.live === null
                ? "Nothing is live yet: this is the first version visitors see."
                : `Live now: ${detail.flow.live.map(({ version, weight }) => `v${version} ${weight}%`).join(" · ")}. After: v${nextVersion} 100%.`,
            ),
            h.p
              .class("faint")
              .children("Visitors see it only while the web-flows flag is on for everyone."),
          ],
          footer: [
            h.button
              .attr("type", "button")
              .class("button")
              .on("click", DraftEditorMessage.ClickedCancelPublish())
              .children("Cancel"),
            h.button
              .attr("type", "button")
              .class("button", "primary")
              .disabled(writing)
              .on("click", DraftEditorMessage.ClickedConfirmPublish())
              .children(writing ? "Publishing…" : `Publish v${nextVersion}`),
          ],
        }),
      ToastRegion(h, { toast: model.toast, onDismiss: DraftEditorMessage.ClickedDismissToast() }),
    );
  },
});
