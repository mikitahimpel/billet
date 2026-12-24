import { Command, UiSchema } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Clock, Effect, Result, Schema } from "effect";
import { Badge } from "../ui/badge.ts";
import { SplitBar } from "../ui/chart.ts";
import { Dialog } from "../ui/dialog.ts";
import { DiffTable } from "../ui/diff.ts";
import { Banner, Card, Field, FieldGroup } from "../ui/field.ts";
import { Segmented } from "../ui/table.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import { relativeTime } from "../ui/time.ts";
import { writeFailureText } from "../ui/admin-http.ts";
import { diffRows } from "./config-diff.ts";
import { FlagForm, formOf, pairedSinceAt, readForm } from "./flag-form.ts";
import { splitShares } from "./flag-list.ts";
import { FlagItem } from "@billet/contracts-admin-api/experiments";
import { AdminClient } from "../ui/admin-client.ts";
import { FlagsTag, putFlag, ReloadPanel } from "./flags-api.ts";
import { LoadLatestButton, latestArrived } from "../ui/conflict.ts";
import { AgeBand, ExperimentStatus, FlagConfig } from "@billet/contracts-domain/flag-config";

const Problem = Schema.Struct({ path: Schema.String, message: Schema.String });

const SaveFailure = Schema.Union([
  Schema.TaggedStruct("Conflict", { current: Schema.NullOr(Schema.Int) }),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Unavailable", { status: Schema.Number }),
]);

/** Where the form is: being edited, read back before a save, or beaten to it by another save. */
const EditorStage = Schema.Union([
  Schema.TaggedStruct("Editing", {
    problems: Schema.Array(Problem),
    notice: Schema.NullOr(Schema.String),
  }),
  Schema.TaggedStruct("Reviewing", { config: FlagConfig }),
  Schema.TaggedStruct("Conflict", { current: Schema.NullOr(Schema.Int) }),
]);
type EditorStage = typeof EditorStage.Type;

export const FlagEditorMessage = UiSchema.TaggedEnum({
  UpdatedDescription: { value: Schema.String },
  UpdatedWeight: { variant: Schema.String, value: Schema.String },
  PickedDefault: { value: Schema.String },
  UpdatedExposure: { value: Schema.String },
  PickedStatus: { value: Schema.String },
  ToggledKilled: { checked: Schema.Boolean },
  UpdatedMinAppVersion: { value: Schema.String },
  UpdatedMaxAppVersion: { value: Schema.String },
  ToggledAgeBand: { band: AgeBand, checked: Schema.Boolean },
  UpdatedPairedSince: { value: Schema.String },
  ClickedPairedSinceNow: {},
  CompletedReadClock: { at: Schema.Number },
  UpdatedPairIds: { value: Schema.String },
  SubmittedForm: {},
  ClickedKeepEditing: {},
  ClickedDiscard: {},
  ClickedSave: {},
  SucceededSaveFlag: { item: FlagItem },
  FailedSaveFlag: { failure: SaveFailure },
  ClickedLoadLatest: {},
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
});
export type FlagEditorMessage = typeof FlagEditorMessage.Type;

export const FlagEditorEvents = UiSchema.TaggedEnum({ Saved: { item: FlagItem } });

export class SaveFlag extends Command.Service<SaveFlag>()("admin/SaveFlag", {
  args: { key: ExperimentKey, config: FlagConfig, expectedVersion: Schema.Int },
  success: FlagEditorMessage,
  mode: "switch",
  invalidates: () => [FlagsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const admin = yield* AdminClient;
      return ({ key, config, expectedVersion }) =>
        putFlag(key, config, expectedVersion).pipe(
          Effect.provideService(AdminClient, admin),
          Effect.map((outcome) =>
            outcome._tag === "Saved"
              ? FlagEditorMessage.SucceededSaveFlag({ item: outcome.item })
              : FlagEditorMessage.FailedSaveFlag({ failure: outcome }),
          ),
        );
    }),
  );
}

const ReadClock = Command.make("ReadClock", {}, () =>
  Clock.currentTimeMillis.pipe(Effect.map((at) => FlagEditorMessage.CompletedReadClock({ at }))),
);

const ToastTimer = Command.make("ToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(FlagEditorMessage.ExpiredToast({ id })),
);

const FlagEditorDef = Html.component({
  name: "FlagEditor",
  props: Schema.Struct({ item: FlagItem, now: Schema.Number }),
  /** `base` is the configuration the form started from and saves against. The props move on when
   * another save lands, but the form keeps its edits until "Load latest" or its own save. */
  model: Schema.Struct({
    base: FlagItem,
    form: FlagForm,
    stage: EditorStage,
    toast: Schema.NullOr(Toast),
  }),
  message: FlagEditorMessage,
  events: FlagEditorEvents,
});

const editing: EditorStage = { _tag: "Editing", problems: [], notice: null };

/** Any edit drops a review in progress, so a save is always of what shows. */
const edit = FlagEditorDef.update(($) => $.evolve({ stage: editing }));

const failureStage = (failure: typeof SaveFailure.Type): EditorStage => {
  switch (failure._tag) {
    case "Conflict":
      return { _tag: "Conflict", current: failure.current };
    case "Refused":
      return { _tag: "Editing", problems: [], notice: failure.message };
    case "Unavailable":
      return { _tag: "Editing", problems: [], notice: writeFailureText(failure.status) };
  }
};

export const FlagEditor = FlagEditorDef.make({
  init: ($) => ({
    base: $.props.item,
    form: formOf($.props.item.config),
    stage: editing,
    toast: null,
  }),
  update: {
    UpdatedDescription: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, description: value }) }),
    UpdatedWeight: ($, { variant, value }) =>
      $.combine(edit).evolve({
        form: (form) => ({ ...form, weights: { ...form.weights, [variant]: value } }),
      }),
    PickedDefault: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, defaultVariant: value }) }),
    UpdatedExposure: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, exposure: value }) }),
    PickedStatus: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, status: value }) }),
    ToggledKilled: ($, { checked }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, killed: checked }) }),
    UpdatedMinAppVersion: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, minAppVersion: value }) }),
    UpdatedMaxAppVersion: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, maxAppVersion: value }) }),
    ToggledAgeBand: ($, { band, checked }) =>
      $.combine(edit).evolve({
        form: (form) => ({
          ...form,
          ageBands: AgeBand.literals.filter((candidate) =>
            candidate === band ? checked : form.ageBands.includes(candidate),
          ),
        }),
      }),
    UpdatedPairedSince: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, pairedSince: value }) }),
    ClickedPairedSinceNow: ($) => $.run(ReadClock.make({})),
    CompletedReadClock: ($, { at }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, pairedSince: pairedSinceAt(at) }) }),
    UpdatedPairIds: ($, { value }) =>
      $.combine(edit).evolve({ form: (form) => ({ ...form, pairIds: value }) }),
    SubmittedForm: ($) => {
      const read = readForm($.model.form);
      return Result.isSuccess(read)
        ? $.evolve({ stage: { _tag: "Reviewing", config: read.success } })
        : $.evolve({ stage: { _tag: "Editing", problems: read.failure, notice: null } });
    },
    ClickedKeepEditing: ($) => $.evolve({ stage: editing }),
    ClickedDiscard: ($) => $.evolve({ form: formOf($.model.base.config), stage: editing }),
    ClickedSave: ($) =>
      $.model.stage._tag === "Reviewing"
        ? $.run(
            SaveFlag.make({
              key: $.model.base.key,
              config: $.model.stage.config,
              expectedVersion: $.model.base.version,
            }),
          )
        : $.model,
    SucceededSaveFlag: ($, { item }) =>
      $.evolve({
        base: item,
        form: formOf(item.config),
        stage: editing,
        toast: {
          id: item.version,
          tone: "good",
          title: `Saved v${item.version}`,
          detail: item.key,
        },
      })
        .run(ToastTimer.make({ id: item.version }))
        .emit(FlagEditorEvents.Saved({ item })),
    FailedSaveFlag: ($, { failure }) =>
      failure._tag === "Conflict"
        ? $.evolve({ stage: failureStage(failure) }).run(ReloadPanel.make())
        : $.evolve({ stage: failureStage(failure) }),
    ClickedLoadLatest: ($) =>
      $.model.stage._tag === "Conflict" &&
      latestArrived($.props.item.version, $.model.base.version, $.model.stage.current)
        ? $.evolve({ base: $.props.item, form: formOf($.props.item.config), stage: editing })
        : $.model,
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
  },
  view: (h, { base: item, form, stage, toast }) => {
    const { now } = h.props;
    const saving = h.isRunning(SaveFlag);
    const problems = stage._tag === "Editing" ? stage.problems : [];
    const problemAt = (path: string) =>
      problems.find((problem) => problem.path === path || problem.path.startsWith(`${path}.`))
        ?.message;
    const invalid = (path: string) => (problemAt(path) === undefined ? "false" : "true");
    const dirty = JSON.stringify(form) !== JSON.stringify(formOf(item.config));
    const numbers = Object.fromEntries(
      Object.entries(form.weights).map(([variant, text]) => [variant, Number(text) || 0]),
    );
    const shares = splitShares(numbers);
    const percentOf = (variant: string) => `${Math.round((shares[variant] ?? 0) * 100)}%`;

    const about = Card(h, {
      title: "About",
      description: "What this flag decides, as the team reads it here and in the history.",
      children: [
        Field(h, {
          label: "Description",
          problem: problemAt("description"),
          children: [
            h.textarea
              .class("textarea")
              .attr("rows", "2")
              .attr("aria-invalid", invalid("description"))
              .value(form.description)
              .on("input", ({ value }) => FlagEditorMessage.UpdatedDescription({ value })),
          ],
        }),
      ],
    });

    const variants = Card(h, {
      title: "Variants",
      description: "Whole-number weights; each variant's share is its weight over the total.",
      children: [
        SplitBar(h, {
          label: item.variants.map((variant) => `${variant} ${percentOf(variant)}`).join(", "),
          shares: item.variants.map((variant) => shares[variant] ?? 0),
        }),
        h.div.class("weights").children(
          item.variants.map((variant, index) =>
            h.label
              .key(variant)
              .class("weight")
              .children(
                h.i.class(`p${index % 4}`).attr("aria-hidden", "true"),
                h.span.class("mono").children(variant),
                h.input
                  .class("input", "num")
                  .attr("inputmode", "numeric")
                  .attr("aria-label", `${variant} weight`)
                  .attr("aria-invalid", invalid(`weights.${variant}`))
                  .value(form.weights[variant] ?? "")
                  .on("input", ({ value }) => FlagEditorMessage.UpdatedWeight({ variant, value })),
                h.output.class("num").children(percentOf(variant)),
                problemAt(`weights.${variant}`) !== undefined &&
                  h.span.class("field-problem").children(problemAt(`weights.${variant}`) ?? ""),
              ),
          ),
        ),
        Field(h, {
          label: "Default variant",
          hint: "Served when killed, outside exposure or not targeted.",
          problem: problemAt("default"),
          children: [
            h.select
              .class("select")
              .value(form.defaultVariant)
              .on("change", ({ value }) => FlagEditorMessage.PickedDefault({ value }))
              .children(
                item.variants.map((variant) =>
                  h.option.key(variant).attr("value", variant).children(variant),
                ),
              ),
          ],
        }),
      ],
    });

    const rollout = Card(h, {
      title: "Rollout",
      description: "Who enters, and whether the flag is serving at all.",
      children: [
        h.div.class("fields").children(
          Field(h, {
            label: "Exposure",
            hint: "Share of eligible pairs that enter, 0 to 100.",
            problem: problemAt("exposure"),
            children: [
              h.div.class("suffixed").children(
                h.input
                  .class("input", "num")
                  .attr("inputmode", "numeric")
                  .attr("aria-invalid", invalid("exposure"))
                  .value(form.exposure)
                  .on("input", ({ value }) => FlagEditorMessage.UpdatedExposure({ value })),
                h.span.attr("aria-hidden", "true").children("%"),
              ),
            ],
          }),
          FieldGroup(h, {
            label: "Status",
            children: [
              Segmented(h, {
                name: `status-${item.key}`,
                label: "Status",
                value: form.status,
                segments: ExperimentStatus.literals.map((status) => ({
                  value: status,
                  label: status[0]?.toUpperCase() + status.slice(1),
                })),
                onPick: (value) => FlagEditorMessage.PickedStatus({ value }),
              }),
            ],
          }),
        ),
        h.label.class("switch", "danger").children(
          h.input
            .attr("type", "checkbox")
            .attr("role", "switch")
            .checked(form.killed)
            .on("change", ({ checked }) => FlagEditorMessage.ToggledKilled({ checked })),
          h.span
            .class("switch-text")
            .children(
              h.span.children("Kill switch"),
              h.span.class("field-hint").children("On: everyone gets the default, overrides too."),
            ),
        ),
      ],
    });

    const targeting = Card(h, {
      title: "Targeting",
      description: "Blank fields mean no limit.",
      children: [
        h.div.class("fields").children(
          Field(h, {
            label: "Min app version",
            hint: "Like 1.4 or 2.0.1+120.",
            problem: problemAt("targeting.minAppVersion"),
            children: [
              h.input
                .class("input", "mono")
                .attr("placeholder", "1.4")
                .attr("aria-invalid", invalid("targeting.minAppVersion"))
                .value(form.minAppVersion)
                .on("input", ({ value }) => FlagEditorMessage.UpdatedMinAppVersion({ value })),
            ],
          }),
          Field(h, {
            label: "Max app version",
            problem: problemAt("targeting.maxAppVersion"),
            children: [
              h.input
                .class("input", "mono")
                .attr("placeholder", "2.0+120")
                .attr("aria-invalid", invalid("targeting.maxAppVersion"))
                .value(form.maxAppVersion)
                .on("input", ({ value }) => FlagEditorMessage.UpdatedMaxAppVersion({ value })),
            ],
          }),
        ),
        FieldGroup(h, {
          label: "Age bands",
          hint: "None checked means everyone. The server doesn't know age bands yet, so checking one excludes everyone for now.",
          children: [
            h.div.class("checks").children(
              AgeBand.literals.map((band) =>
                h.label
                  .key(band)
                  .class("check")
                  .children(
                    h.input
                      .attr("type", "checkbox")
                      .checked(form.ageBands.includes(band))
                      .on("change", ({ checked }) =>
                        FlagEditorMessage.ToggledAgeBand({ band, checked }),
                      ),
                    band,
                  ),
              ),
            ),
          ],
        }),
        Field(h, {
          label: "Paired since (UTC)",
          hint: "Only pairs formed at or after this moment enter, so set it to when the experiment starts.",
          problem: problemAt("targeting.pairedSince"),
          children: [
            h.div.class("inline-control").children(
              h.input
                .class("input", "mono")
                .attr("placeholder", "2026-11-05T09:30Z")
                .attr("aria-invalid", invalid("targeting.pairedSince"))
                .value(form.pairedSince)
                .on("input", ({ value }) => FlagEditorMessage.UpdatedPairedSince({ value })),
              h.button
                .attr("type", "button")
                .class("button")
                .attr("aria-label", "Paired since now")
                .on("click", FlagEditorMessage.ClickedPairedSinceNow())
                .children("Now"),
            ),
          ],
        }),
        Field(h, {
          label: "Pair ids",
          hint: "One per line. Blank means all pairs.",
          problem: problemAt("targeting.pairIds"),
          children: [
            h.textarea
              .class("textarea", "mono")
              .attr("rows", "3")
              .attr("spellcheck", "false")
              .attr("aria-invalid", invalid("targeting.pairIds"))
              .value(form.pairIds)
              .on("input", ({ value }) => FlagEditorMessage.UpdatedPairIds({ value })),
          ],
        }),
      ],
    });

    const notice =
      stage._tag === "Conflict"
        ? Banner(h, {
            tone: "warn",
            children: [
              h.p.children(
                `Someone else saved ${item.key} while you were editing (now v${stage.current ?? "?"}). Load the latest, then re-apply your edits.`,
              ),
              LoadLatestButton(
                h,
                latestArrived(h.props.item.version, item.version, stage.current),
                FlagEditorMessage.ClickedLoadLatest(),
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
                      ? "One field needs a fix before review."
                      : `${problems.length} fields need a fix before review.`,
                  ),
                ],
              })
            : null;

    const reviewing = stage._tag === "Reviewing" ? stage.config : null;
    const changes = reviewing === null ? [] : diffRows(item.config, reviewing);
    const review = Dialog(h, {
      open: reviewing !== null,
      title: changes.length === 0 ? "Nothing changed" : `Review changes to ${item.key}`,
      description:
        changes.length === 0
          ? "The form matches what is live."
          : `${changes.length} ${changes.length === 1 ? "field" : "fields"} · v${item.version} → v${item.version + 1}. Pairs get it on their next fetch.`,
      onCancel: FlagEditorMessage.ClickedKeepEditing(),
      body: [
        changes.length > 0 &&
          DiffTable(h, {
            rows: changes,
            beforeLabel: `Live · v${item.version}`,
            afterLabel: `New · v${item.version + 1}`,
          }),
      ],
      footer: [
        h.button
          .attr("type", "button")
          .class("button")
          .on("click", FlagEditorMessage.ClickedKeepEditing())
          .children("Keep editing"),
        changes.length > 0 &&
          h.button
            .attr("type", "button")
            .class("button", "primary")
            .disabled(saving)
            .on("click", FlagEditorMessage.ClickedSave())
            .children(
              saving && h.span.class("spinner").attr("aria-hidden", "true"),
              saving ? "Saving…" : `Save v${item.version + 1}`,
            ),
      ],
    });

    const saveBar = h.div
      .class("save-bar", dirty && "dirty")
      .children(
        h.span
          .class("save-state")
          .children(
            dirty
              ? Badge(h, { tone: "warn", text: "Unsaved changes", dot: true })
              : h.span
                  .class("faint")
                  .children(
                    item.version === 0 || item.updatedAt === null
                      ? "Never edited"
                      : `v${item.version} · changed ${relativeTime(item.updatedAt, now)} by ${item.updatedBy ?? "unknown"}`,
                  ),
          ),
        h.div
          .class("actions")
          .children(
            h.button
              .attr("type", "button")
              .class("button", "ghost")
              .disabled(!dirty)
              .on("click", FlagEditorMessage.ClickedDiscard())
              .children("Discard"),
            h.button
              .attr("type", "submit")
              .class("button", "primary")
              .disabled(!dirty)
              .children("Review changes"),
          ),
      );

    return h.form
      .class("editor")
      .attr("aria-label", `Edit ${item.key}`)
      .attr("novalidate", "")
      .on("submit", FlagEditorMessage.SubmittedForm())
      .children(
        about,
        variants,
        rollout,
        targeting,
        notice,
        saveBar,
        review,
        ToastRegion(h, { toast, onDismiss: FlagEditorMessage.ClickedDismissToast() }),
      );
  },
});
