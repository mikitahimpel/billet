import { Command, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { AppStatus } from "@billet/contracts-http-api/status";
import { Effect, Result, Schema } from "effect";
import { diffRows } from "../flags/config-diff.ts";
import { ReloadPanel } from "../flags/flags-api.ts";
import { Badge } from "../ui/badge.ts";
import { Dialog } from "../ui/dialog.ts";
import { DiffTable } from "../ui/diff.ts";
import { Banner, Card, Field } from "../ui/field.ts";
import { formatMoment } from "../ui/format.ts";
import { relativeTime } from "../ui/time.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import { writeFailureText } from "../ui/admin-http.ts";
import { PhonePreview } from "./phone-preview.ts";
import { StoredAppStatus as StoredStatus } from "@billet/contracts-admin-api/operations";
import { AdminClient } from "../ui/admin-client.ts";
import { putStatus, type StatusSaveOutcome, StatusTag } from "./status-api.ts";
import {
  analyticsState,
  confirmLabel,
  confirmTitle,
  formOf,
  fromLocalInput,
  needsConfirmation,
  readForm,
  savedText,
  StatusForm,
  stateTitle,
  weightOf,
} from "./status-form.ts";
import { LoadLatestButton, latestArrived } from "../ui/conflict.ts";

const Problem = Schema.Struct({ path: Schema.String, message: Schema.String });

const SaveFailure = Schema.Union([
  Schema.TaggedStruct("Conflict", { current: Schema.NullOr(Schema.Int) }),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
type SaveFailure = typeof SaveFailure.Type;

/** Being edited (with what the last try found), or waiting for the confirmation a switch needs. */
const EditorStage = Schema.Union([
  Schema.TaggedStruct("Editing", {
    problems: Schema.Array(Problem),
    notice: Schema.NullOr(Schema.String),
  }),
  Schema.TaggedStruct("Confirming", { status: AppStatus }),
  Schema.TaggedStruct("Conflict", { current: Schema.NullOr(Schema.Int) }),
]);
type EditorStage = typeof EditorStage.Type;

export const StatusEditorMessage = UiSchema.TaggedEnum({
  ToggledActive: { checked: Schema.Boolean },
  UpdatedMessageText: { value: Schema.String },
  UpdatedMessageKey: { value: Schema.String },
  UpdatedUntil: { value: Schema.String },
  ClickedClearUntil: {},
  UpdatedMinVersion: { value: Schema.String },
  UpdatedNoticeText: { value: Schema.String },
  UpdatedNoticeKey: { value: Schema.String },
  ToggledAnalytics: { checked: Schema.Boolean },
  SubmittedForm: {},
  ClickedCancelConfirm: {},
  ClickedConfirm: {},
  ClickedDiscard: {},
  ClickedLoadLatest: {},
  SucceededSaveStatus: { status: AppStatus },
  FailedSaveStatus: { failure: SaveFailure },
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
});

export class SaveStatus extends Command.Service<SaveStatus>()("admin/SaveStatus", {
  args: { status: AppStatus, expectedVersion: Schema.Int },
  success: StatusEditorMessage,
  mode: "switch",
  invalidates: () => [StatusTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ status, expectedVersion }) =>
        putStatus(status, expectedVersion).pipe(
          Effect.provideService(AdminClient, admin),
          Effect.map((outcome: StatusSaveOutcome) =>
            outcome._tag === "Saved"
              ? StatusEditorMessage.SucceededSaveStatus({ status: outcome.status })
              : StatusEditorMessage.FailedSaveStatus({ failure: outcome }),
          ),
        );
    }),
  );
}

const ToastTimer = Command.make("StatusToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(StatusEditorMessage.ExpiredToast({ id })),
);

const StatusEditorDef = Html.component({
  name: "StatusEditor",
  props: Schema.Struct({ stored: StoredStatus, now: Schema.Number, zone: Schema.String }),
  /** `base` is what the form started from and saves against; the props move on after a save or a
   * reload, and the form follows them only through a save, "Discard edits" or a conflict. */
  model: Schema.Struct({
    base: StoredStatus,
    form: StatusForm,
    stage: EditorStage,
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: StatusEditorMessage,
});

const editing: EditorStage = { _tag: "Editing", problems: [], notice: null };

const edit = StatusEditorDef.update(($) =>
  $.model.stage._tag === "Editing" && $.model.stage.problems.length === 0
    ? $.model
    : $.evolve({ stage: editing }),
);

const failureNotice = (failure: Exclude<SaveFailure, { _tag: "Conflict" }>): string => {
  switch (failure._tag) {
    case "Refused":
      return failure.message;
    case "Failed":
      return writeFailureText(failure.status);
  }
};

/** Where the "back around" field says what it will send, in the reader's zone and in UTC. */
const untilHint = (value: string, now: number, zone: string): string => {
  const iso = fromLocalInput(value);
  if (iso === undefined) return `Blank means no time is shown. Your time zone: ${zone}.`;
  const past = Date.parse(iso) < now ? " This is in the past." : "";
  return `${formatMoment(Date.parse(iso))} your time (${zone}) · sent as ${iso}.${past}`;
};

export const StatusEditor = StatusEditorDef.make({
  init: ($) => ({
    base: $.props.stored,
    form: formOf($.props.stored.status),
    stage: editing,
    toast: null,
    toastCount: 0,
  }),
  update: {
    ToggledActive: ($, { checked }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, active: checked }) }),
    UpdatedMessageText: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, messageText: value }) }),
    UpdatedMessageKey: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, messageKey: value }) }),
    UpdatedUntil: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, until: value }) }),
    ClickedClearUntil: ($) => $.combine(edit).evolve({ form: (form) => ({ ...form, until: "" }) }),
    UpdatedMinVersion: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, minVersion: value }) }),
    UpdatedNoticeText: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, noticeText: value }) }),
    UpdatedNoticeKey: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, noticeKey: value }) }),
    ToggledAnalytics: ($, { checked }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, analytics: checked }) }),
    SubmittedForm: ($) => {
      const read = readForm($.model.form, $.model.base.status);
      if (Result.isFailure(read)) {
        return $.evolve({ stage: { _tag: "Editing", problems: read.failure, notice: null } });
      }
      if (needsConfirmation(weightOf($.model.base.status, read.success))) {
        return $.evolve({ stage: { _tag: "Confirming", status: read.success } });
      }
      return $.evolve({ stage: editing }).run(
        SaveStatus.make({ status: read.success, expectedVersion: $.model.base.version }),
      );
    },
    ClickedCancelConfirm: ($) => $.evolve({ stage: editing }),
    ClickedConfirm: ($) =>
      $.model.stage._tag === "Confirming"
        ? $.run(
            SaveStatus.make({
              status: $.model.stage.status,
              expectedVersion: $.model.base.version,
            }),
          )
        : $.model,
    ClickedDiscard: ($) =>
      $.evolve({ base: $.props.stored, form: formOf($.props.stored.status), stage: editing }),
    ClickedLoadLatest: ($) =>
      $.model.stage._tag === "Conflict" &&
      latestArrived($.props.stored.version, $.model.base.version, $.model.stage.current)
        ? $.evolve({ base: $.props.stored, form: formOf($.props.stored.status), stage: editing })
        : $.model,
    SucceededSaveStatus: ($, { status }) => {
      const id = $.model.toastCount + 1;
      const base = { ...$.model.base, status, version: $.model.base.version + 1 };
      return $.evolve({
        base,
        form: formOf(status),
        stage: editing,
        toastCount: id,
        toast: {
          id,
          tone: "good",
          title: savedText(status),
          detail: "Reaches apps in about a minute.",
        },
      }).run(ToastTimer.make({ id }));
    },
    FailedSaveStatus: ($, { failure }) =>
      failure._tag === "Conflict"
        ? $.evolve({ stage: { _tag: "Conflict", current: failure.current } }).run(
            ReloadPanel.make(),
          )
        : $.evolve({ stage: { _tag: "Editing", problems: [], notice: failureNotice(failure) } }),
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
  },
  view: (h, { base, form, stage, toast }) => {
    const { now, zone, stored: live } = h.props;
    const saving = h.isRunning(SaveStatus);
    const saved = base.status;
    const problems = stage._tag === "Editing" ? stage.problems : [];
    const problemAt = (path: string) =>
      problems.find((problem) => problem.path === path || problem.path.startsWith(`${path}.`))
        ?.message;
    const invalid = (path: string) => (problemAt(path) === undefined ? "false" : "true");
    const preview = readForm(form, saved);
    const dirty = JSON.stringify(form) !== JSON.stringify(formOf(saved));

    const notice =
      stage._tag === "Conflict"
        ? Banner(h, {
            tone: "warn",
            children: [
              h.p.children(
                `Someone else changed the status while you were editing (now v${stage.current ?? "?"}). Load the latest, then make your change again.`,
              ),
              LoadLatestButton(
                h,
                latestArrived(live.version, base.version, stage.current),
                StatusEditorMessage.ClickedLoadLatest(),
              ),
            ],
          })
        : stage._tag === "Editing" && stage.notice !== null
          ? Banner(h, { tone: "bad", children: [h.p.children(stage.notice)] })
          : stage._tag === "Editing" && problems.length > 0
            ? Banner(h, {
                tone: "bad",
                children: [
                  h.p.children(
                    problems.length === 1
                      ? "One field needs a fix before saving."
                      : `${problems.length} fields need a fix before saving.`,
                  ),
                ],
              })
            : null;

    const confirming = stage._tag === "Confirming" ? stage.status : null;
    const weight = confirming === null ? null : weightOf(saved, confirming);
    const confirm = Dialog(h, {
      open: confirming !== null,
      title: weight === null ? "" : confirmTitle(weight),
      onCancel: StatusEditorMessage.ClickedCancelConfirm(),
      body: [
        weight?.turnOn === true &&
          h.p.children(
            "Every write is refused for all users until you turn it off. Apps show the maintenance screen within about a minute.",
          ),
        weight?.turnOff === true && h.p.children("Apps go back to normal within about a minute."),
        weight?.analyticsOff === true &&
          h.p.children(
            "Apps stop reporting events and drop what they hold; the server drops what still arrives. The “In the app” counts stop until you turn it back on.",
          ),
        confirming !== null &&
          DiffTable(h, {
            rows: diffRows(saved, confirming),
            beforeLabel: `Live · v${base.version}`,
            afterLabel: `New · v${base.version + 1}`,
          }),
      ],
      footer: [
        h.button
          .attr("type", "button")
          .class("button")
          .on("click", StatusEditorMessage.ClickedCancelConfirm())
          .children("Cancel"),
        weight !== null &&
          h.button
            .attr("type", "button")
            .class("button", weight.turnOn || weight.analyticsOff ? "danger" : "primary")
            .disabled(saving)
            .on("click", StatusEditorMessage.ClickedConfirm())
            .children(
              saving && h.span.class("spinner").attr("aria-hidden", "true"),
              confirmLabel(weight),
            ),
      ],
    });

    const stateHead = h.div.class("status-now").children(
      h.div.children(
        h.h2.children(stateTitle(saved, form)),
        h.p.children(
          `${form.active ? "Every write is refused for everyone: no notes, no pairing, no settings." : "Apps work as usual."} ${form.analytics ? "Product analytics is on." : "Product analytics is off."}`,
        ),
      ),
      h.label.class("switch", "danger").children(
        h.input
          .attr("type", "checkbox")
          .attr("role", "switch")
          .attr("aria-label", "Maintenance")
          .attr("aria-description", "Takes effect when you save.")
          .checked(form.active)
          .on("change", ({ checked }) => StatusEditorMessage.ToggledActive({ checked })),
      ),
    );

    const screen = Card(h, {
      title: "Maintenance screen",
      children: [
        Field(h, {
          label: "Message",
          hint: "Shown when the app has no string for the key. Blank sends none.",
          problem: problemAt("maintenance.message.text"),
          children: [
            h.textarea
              .class("textarea")
              .attr("rows", "2")
              .attr("maxlength", "280")
              .attr("aria-invalid", invalid("maintenance.message.text"))
              .value(form.messageText)
              .on("input", ({ value }) => StatusEditorMessage.UpdatedMessageText({ value })),
          ],
        }),
        h.div.class("fields").children(
          Field(h, {
            label: "Message key",
            hint: "Names a string the app may carry.",
            problem: problemAt("maintenance.message.key"),
            children: [
              h.input
                .class("input", "mono")
                .attr("maxlength", "80")
                .attr("autocomplete", "off")
                .attr("spellcheck", "false")
                .attr("aria-invalid", invalid("maintenance.message.key"))
                .value(form.messageKey)
                .on("input", ({ value }) => StatusEditorMessage.UpdatedMessageKey({ value })),
            ],
          }),
          Field(h, {
            label: "Back around (your time)",
            hint: untilHint(form.until, now, zone),
            problem: problemAt("maintenance.until"),
            children: [
              h.div.class("inline-control").children(
                h.input
                  .class("input")
                  .attr("type", "datetime-local")
                  .attr("max", "9999-12-31T23:59")
                  .attr("aria-invalid", invalid("maintenance.until"))
                  .value(form.until)
                  .on("input", ({ value }) => StatusEditorMessage.UpdatedUntil({ value })),
                h.button
                  .attr("type", "button")
                  .class("button", "ghost")
                  .attr("aria-label", "Clear until")
                  .on("click", StatusEditorMessage.ClickedClearUntil())
                  .children("Clear"),
              ),
            ],
          }),
        ),
      ],
    });

    const minimum = Card(h, {
      title: "Minimum build",
      children: [
        Field(h, {
          label: "Oldest build that may run",
          hint: "Like 1.2 or 1.2.0+14. Older apps show “Update billet” and nothing else. Blank means no minimum.",
          problem: problemAt("minVersion"),
          children: [
            h.input
              .class("input", "mono")
              .attr("placeholder", "e.g. 1.2 or 1.2.0+14")
              .attr("autocomplete", "off")
              .attr("spellcheck", "false")
              .attr("aria-invalid", invalid("minVersion"))
              .value(form.minVersion)
              .on("input", ({ value }) => StatusEditorMessage.UpdatedMinVersion({ value })),
          ],
        }),
      ],
    });

    const noticeCard = Card(h, {
      title: "Notice",
      children: [
        Field(h, {
          label: "Notice text",
          hint: "A soft line apps show until it's dismissed. Blank removes it.",
          problem: problemAt("notice.text"),
          children: [
            h.textarea
              .class("textarea")
              .attr("rows", "2")
              .attr("maxlength", "280")
              .attr("aria-invalid", invalid("notice.text"))
              .value(form.noticeText)
              .on("input", ({ value }) => StatusEditorMessage.UpdatedNoticeText({ value })),
          ],
        }),
        Field(h, {
          label: "Notice key",
          problem: problemAt("notice.key"),
          children: [
            h.input
              .class("input", "mono")
              .attr("maxlength", "80")
              .attr("autocomplete", "off")
              .attr("spellcheck", "false")
              .attr("aria-invalid", invalid("notice.key"))
              .value(form.noticeKey)
              .on("input", ({ value }) => StatusEditorMessage.UpdatedNoticeKey({ value })),
          ],
        }),
      ],
    });

    const analytics = Card(h, {
      title: "Product analytics",
      children: [
        h.label.class("switch").children(
          h.input
            .attr("type", "checkbox")
            .attr("role", "switch")
            .checked(form.analytics)
            .on("change", ({ checked }) => StatusEditorMessage.ToggledAnalytics({ checked })),
          h.span
            .class("switch-text")
            .children(
              h.span.children(
                "Apps report what people do in the app · ",
                h.span.class("muted").children(analyticsState(saved, form)),
              ),
              h.span
                .class("field-hint")
                .children(
                  "Off: apps stop reporting events and drop what they hold; the server drops what still arrives.",
                ),
            ),
        ),
      ],
    });

    const saveBar = h.div.class("save-bar", dirty && "dirty").children(
      h.span
        .class("save-state")
        .children(
          dirty
            ? Badge(h, { tone: "warn", text: "Unsaved changes", dot: true })
            : h.span
                .class("faint")
                .children(
                  live.version === 0
                    ? "Never set: apps get the normal status."
                    : `v${live.version} · ${relativeTime(live.updatedAt, now)} by ${live.updatedBy ?? "unknown"} · reaches apps in about a minute`,
                ),
        ),
      h.div.class("actions").children(
        h.button
          .attr("type", "button")
          .class("button", "ghost")
          .disabled(!dirty)
          .on("click", StatusEditorMessage.ClickedDiscard())
          .children("Discard edits"),
        h.button
          .attr("type", "submit")
          .class("button", "primary")
          .disabled(saving)
          .children(saving && h.span.class("spinner").attr("aria-hidden", "true"), "Save"),
      ),
    );

    return h.div.class("status-layout").children(
      h.form
        .class("editor", "status-form", form.active && "on")
        .attr("aria-label", "Service status")
        .attr("novalidate", "")
        .on("submit", StatusEditorMessage.SubmittedForm())
        .children(stateHead, notice, screen, minimum, noticeCard, analytics, saveBar, confirm),
      PhonePreview(h, { status: Result.isSuccess(preview) ? preview.success : saved }),
      ToastRegion(h, { toast, onDismiss: StatusEditorMessage.ClickedDismissToast() }),
    );
  },
});
