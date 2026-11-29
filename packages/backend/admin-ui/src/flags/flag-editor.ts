import { Command, UiSchema, type View } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { AgeBand, ExperimentStatus } from "@billet/backend-flags/experiments";
import { FlagConfig } from "@billet/backend-flags/flag-config";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Clock, Effect, Result, Schema } from "effect";
import { HttpClient } from "effect/http";
import { relativeTime } from "../ui/time.ts";
import { diffConfig, showValue } from "./config-diff.ts";
import { FlagForm, formOf, pairedSinceAt, readForm } from "./flag-form.ts";
import { splitShares } from "./flag-list.ts";
import { FlagItem, FlagsTag, putFlag, ReloadPanel } from "./flags-api.ts";

const Problem = Schema.Struct({ path: Schema.String, message: Schema.String });

const SaveFailure = Schema.Union([
  Schema.TaggedStruct("Conflict", { current: Schema.NullOr(Schema.Int) }),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Unavailable", {}),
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
});
export type FlagEditorMessage = typeof FlagEditorMessage.Type;

export const FlagEditorEvents = UiSchema.TaggedEnum({ Saved: { item: FlagItem } });

const UNAVAILABLE = "The Worker did not answer. Nothing was saved; try again.";

export class SaveFlag extends Command.Service<SaveFlag>()("admin/SaveFlag", {
  args: { key: ExperimentKey, config: FlagConfig, expectedVersion: Schema.Int },
  success: FlagEditorMessage,
  mode: "switch",
  invalidates: () => [FlagsTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ key, config, expectedVersion }) =>
        putFlag(client, key, config, expectedVersion).pipe(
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

const FlagEditorDef = Html.component({
  name: "FlagEditor",
  props: Schema.Struct({ item: FlagItem, now: Schema.Number }),
  /** `base` is the configuration the form started from and saves against. The props move on when
   * another save lands, but the form keeps its edits until "Load latest" or its own save. */
  model: Schema.Struct({ base: FlagItem, form: FlagForm, stage: EditorStage }),
  message: FlagEditorMessage,
  events: FlagEditorEvents,
});

const editing: EditorStage = { _tag: "Editing", problems: [], notice: null };

/** Any edit drops a review in progress, as the old panel did, so a save is always of what shows. */
const edit = FlagEditorDef.update(($) => $.evolve({ stage: editing }));

const failureStage = (failure: typeof SaveFailure.Type): EditorStage => {
  switch (failure._tag) {
    case "Conflict":
      return { _tag: "Conflict", current: failure.current };
    case "Refused":
      return { _tag: "Editing", problems: [], notice: failure.message };
    case "Unavailable":
      return { _tag: "Editing", problems: [], notice: UNAVAILABLE };
  }
};

export const FlagEditor = FlagEditorDef.make({
  init: ($) => ({ base: $.props.item, form: formOf($.props.item.config), stage: editing }),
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
      $.evolve({ base: item, form: formOf(item.config), stage: editing }).emit(
        FlagEditorEvents.Saved({ item }),
      ),
    FailedSaveFlag: ($, { failure }) => $.evolve({ stage: failureStage(failure) }),
    ClickedLoadLatest: ($) =>
      $.evolve({ base: $.props.item, form: formOf($.props.item.config), stage: editing }).run(
        ReloadPanel.make(),
      ),
  },
  view: (h, { base: item, form, stage }) => {
    const { now } = h.props;
    const problems = stage._tag === "Editing" ? stage.problems : [];
    const problemAt = (path: string) =>
      problems.find((problem) => problem.path === path || problem.path.startsWith(`${path}.`));
    const field = (
      label: string,
      path: string,
      control: View.Content<FlagEditorMessage>,
      hint?: string,
    ) => {
      const problem = problemAt(path);
      return h.label
        .key(path)
        .class("field", problem !== undefined && "invalid")
        .children(
          h.span.class("label").children(label),
          control,
          problem !== undefined && h.span.class("problem").children(problem.message),
          hint !== undefined && h.span.class("hint").children(hint),
        );
    };
    const numbers = Object.fromEntries(
      Object.entries(form.weights).map(([variant, text]) => [variant, Number(text) || 0]),
    );
    const shares = splitShares(numbers);

    const weights = h.fieldset.children(
      h.legend.children("Variants"),
      h.div.class("weights").children(
        item.variants.map((variant) =>
          h.label
            .key(variant)
            .class("weight", problemAt(`weights.${variant}`) !== undefined && "invalid")
            .children(
              h.span.class("mono").children(variant),
              h.input
                .attr("inputmode", "numeric")
                .attr("aria-label", `${variant} weight`)
                .value(form.weights[variant] ?? "")
                .on("input", ({ value }) => FlagEditorMessage.UpdatedWeight({ variant, value })),
              h.output.children(`${Math.round((shares[variant] ?? 0) * 100)}%`),
            ),
        ),
      ),
      field(
        "Default variant",
        "default",
        h.select
          .value(form.defaultVariant)
          .on("change", ({ value }) => FlagEditorMessage.PickedDefault({ value }))
          .children(
            item.variants.map((variant) =>
              h.option.key(variant).attr("value", variant).children(variant),
            ),
          ),
        "Served when killed, outside exposure or not targeted.",
      ),
    );

    const rollout = h.fieldset.children(
      h.legend.children("Rollout"),
      h.div.class("row").children(
        field(
          "Exposure, %",
          "exposure",
          h.input
            .attr("inputmode", "numeric")
            .value(form.exposure)
            .on("input", ({ value }) => FlagEditorMessage.UpdatedExposure({ value })),
          "Share of eligible pairs that enter.",
        ),
        field(
          "Status",
          "status",
          h.select
            .value(form.status)
            .on("change", ({ value }) => FlagEditorMessage.PickedStatus({ value }))
            .children(
              ExperimentStatus.literals.map((status) =>
                h.option.key(status).attr("value", status).children(status),
              ),
            ),
        ),
      ),
      h.label.class("check").children(
        h.input
          .attr("type", "checkbox")
          .checked(form.killed)
          .on("change", ({ checked }) => FlagEditorMessage.ToggledKilled({ checked })),
        "Killed: everyone gets the default",
      ),
    );

    const targeting = h.fieldset.children(
      h.legend.children("Targeting"),
      h.div.class("row").children(
        field(
          "Min app version",
          "targeting.minAppVersion",
          h.input
            .attr("placeholder", "e.g. 1.4")
            .value(form.minAppVersion)
            .on("input", ({ value }) => FlagEditorMessage.UpdatedMinAppVersion({ value })),
        ),
        field(
          "Max app version",
          "targeting.maxAppVersion",
          h.input
            .attr("placeholder", "e.g. 2.0+120")
            .value(form.maxAppVersion)
            .on("input", ({ value }) => FlagEditorMessage.UpdatedMaxAppVersion({ value })),
        ),
      ),
      h.p.class("hint").children("Like 1.4 or 2.0.1+120. Blank means no limit."),
      h.div.class("field").children(
        h.span.class("label").children("Age bands"),
        h.div.children(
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
        h.span
          .class("hint")
          .children(
            "None checked means everyone. The server doesn't know age bands yet, so checking one excludes everyone for now.",
          ),
      ),
      h.div.class("row").children(
        field(
          "Paired since (UTC)",
          "targeting.pairedSince",
          h.input
            .class("mono")
            .attr("placeholder", "e.g. 2026-11-05T09:30Z")
            .value(form.pairedSince)
            .on("input", ({ value }) => FlagEditorMessage.UpdatedPairedSince({ value })),
        ),
        h.button
          .attr("type", "button")
          .class("quiet")
          .attr("aria-label", "Paired since now")
          .on("click", FlagEditorMessage.ClickedPairedSinceNow())
          .children("Now"),
      ),
      h.p
        .class("hint")
        .children(
          "Only pairs formed at or after this moment enter, so set it to when the experiment starts. Blank means pairs of any age.",
        ),
      field(
        "Pair ids",
        "targeting.pairIds",
        h.textarea
          .class("mono")
          .attr("rows", "3")
          .attr("spellcheck", "false")
          .value(form.pairIds)
          .on("input", ({ value }) => FlagEditorMessage.UpdatedPairIds({ value })),
        "One per line. Blank means all pairs.",
      ),
    );

    const review = (config: FlagConfig) => {
      const changes = diffConfig(item.config, config);
      return h.section
        .class("review")
        .attr("aria-label", "Changes to save")
        .children(
          h.h3.children(changes.length === 0 ? "Nothing changed" : "Review before saving"),
          h.p.class("hint").children(`v${item.version} → v${item.version + 1}`),
          changes.length === 0
            ? h.p.class("hint").children("The form matches what is live.")
            : h.ul
                .class("diff")
                .children(
                  changes.map((change) =>
                    h.li
                      .key(change.path)
                      .children(
                        h.span.class("path").children(change.path),
                        h.span.class("was").children(showValue(change.before)),
                        h.span.class("now").children(showValue(change.after)),
                      ),
                  ),
                ),
          h.div.class("actions").children(
            changes.length > 0 &&
              h.button
                .class("primary")
                .disabled(h.isRunning(SaveFlag))
                .on("click", FlagEditorMessage.ClickedSave())
                .children(h.isRunning(SaveFlag) ? "Saving…" : `Save v${item.version + 1}`),
            h.button.on("click", FlagEditorMessage.ClickedKeepEditing()).children("Keep editing"),
          ),
        );
    };

    const notice =
      stage._tag === "Conflict"
        ? h.div
            .class("notice")
            .attr("role", "alert")
            .children(
              h.p.children(
                `Someone else changed ${item.key} while you were editing (now v${stage.current ?? "?"}). Load the latest, then re-apply your edits.`,
              ),
              h.button.on("click", FlagEditorMessage.ClickedLoadLatest()).children("Load latest"),
            )
        : stage._tag === "Editing" && stage.notice !== null
          ? h.div.class("notice").attr("role", "alert").children(stage.notice)
          : stage._tag === "Editing" && stage.problems.length > 0
            ? h.div
                .class("notice")
                .attr("role", "alert")
                .children(`${stage.problems.length} field(s) need a fix before review.`)
            : null;

    return h.form
      .class("box", "form")
      .attr("aria-label", `Edit ${item.key}`)
      .on("submit", FlagEditorMessage.SubmittedForm())
      .children(
        h.fieldset.children(
          h.legend.children("About"),
          field(
            "Description",
            "description",
            h.textarea
              .attr("rows", "2")
              .value(form.description)
              .on("input", ({ value }) => FlagEditorMessage.UpdatedDescription({ value })),
          ),
        ),
        weights,
        rollout,
        targeting,
        notice,
        stage._tag === "Reviewing" && review(stage.config),
        h.div
          .class("actions")
          .children(
            stage._tag !== "Reviewing" &&
              h.button.attr("type", "submit").class("primary").children("Review changes"),
            h.button
              .attr("type", "button")
              .class("quiet")
              .on("click", FlagEditorMessage.ClickedDiscard())
              .children("Discard edits"),
            h.span
              .class("hint")
              .children(
                item.version === 0 || item.updatedAt === null
                  ? "Never edited"
                  : `v${item.version} · changed ${relativeTime(item.updatedAt, now)} by ${item.updatedBy ?? "unknown"}`,
              ),
          ),
      );
  },
});
