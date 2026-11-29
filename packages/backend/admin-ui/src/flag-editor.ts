import { Command, UiSchema, type View } from "@effect/ui";
import { Switch } from "@effect/ui-kit";
import { Html } from "@effect/ui/html";
import { FlagConfig } from "@billet/backend-flags/flag-config";
import { ExperimentStatus } from "@billet/backend-flags/experiments";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { Effect, Exit, Schema } from "effect";
import { HttpClient } from "effect/http";
import { diffConfig } from "./config-diff.ts";
import { FlagItem, FlagsTag, putFlag } from "./flags-api.ts";

/** What the person typed, kept as text so a half-typed number is never lost. */
const FlagForm = Schema.Struct({
  description: Schema.String,
  exposure: Schema.String,
  defaultVariant: Schema.String,
  status: Schema.String,
  killed: Schema.Boolean,
  weights: Schema.Record(Schema.String, Schema.String),
});
type FlagForm = typeof FlagForm.Type;

const EditorStage = Schema.Union([
  Schema.TaggedStruct("Editing", { problem: Schema.NullOr(Schema.String) }),
  Schema.TaggedStruct("Reviewing", { config: FlagConfig }),
  Schema.TaggedStruct("Conflict", {}),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
]);

export const FlagEditorMessage = UiSchema.TaggedEnum({
  UpdatedDescription: { value: Schema.String },
  UpdatedExposure: { value: Schema.String },
  UpdatedWeight: { variant: Schema.String, value: Schema.String },
  PickedDefault: { value: Schema.String },
  PickedStatus: { value: Schema.String },
  ToggledKilled: { checked: Schema.Boolean },
  SubmittedForm: {},
  ClickedBackToForm: {},
  ClickedSave: {},
  SucceededSaveFlag: { item: FlagItem },
  ConflictedSaveFlag: {},
  FailedSaveFlag: { message: Schema.String },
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
      const client = yield* HttpClient.HttpClient;
      return ({ key, config, expectedVersion }) =>
        putFlag(client, key, config, expectedVersion).pipe(
          Effect.map((outcome) => {
            switch (outcome._tag) {
              case "Saved":
                return FlagEditorMessage.SucceededSaveFlag({ item: outcome.item });
              case "Conflict":
                return FlagEditorMessage.ConflictedSaveFlag();
              case "Refused":
                return FlagEditorMessage.FailedSaveFlag({ message: outcome.message });
            }
          }),
          Effect.catch(() =>
            Effect.succeed(
              FlagEditorMessage.FailedSaveFlag({ message: "The Worker did not answer." }),
            ),
          ),
        );
    }),
  );
}

const formOf = (config: FlagConfig): FlagForm => ({
  description: config.description,
  exposure: String(config.exposure),
  defaultVariant: config.default,
  status: config.status,
  killed: config.killed,
  weights: Object.fromEntries(
    Object.entries(config.weights).map(([variant, weight]) => [variant, String(weight)]),
  ),
});

const WHOLE_NUMBER = /^\d+$/;
const numberOf = (text: string): number => (WHOLE_NUMBER.test(text) ? Number(text) : Number.NaN);

/** The shared contract decides what is valid, so the page and the Worker cannot disagree. */
const decodeForm = (form: FlagForm, item: FlagItem) =>
  Schema.decodeUnknownExit(FlagConfig)({
    description: form.description,
    exposure: numberOf(form.exposure),
    default: form.defaultVariant,
    status: form.status,
    killed: form.killed,
    weights: Object.fromEntries(
      Object.entries(form.weights).map(([variant, text]) => [variant, numberOf(text)]),
    ),
    targeting: item.config.targeting,
  });

const FlagEditorDef = Html.component({
  name: "FlagEditor",
  props: Schema.Struct({ item: FlagItem }),
  model: Schema.Struct({ form: FlagForm, stage: EditorStage }),
  message: FlagEditorMessage,
  events: FlagEditorEvents,
});

const editing = { _tag: "Editing", problem: null } as const;

export const FlagEditor = FlagEditorDef.make({
  init: ($) => ({ form: formOf($.props.item.config), stage: editing }),
  update: {
    UpdatedDescription: ($, { value }) =>
      $.evolve({ form: (form) => ({ ...form, description: value }) }),
    UpdatedExposure: ($, { value }) => $.evolve({ form: (form) => ({ ...form, exposure: value }) }),
    UpdatedWeight: ($, { variant, value }) =>
      $.evolve({
        form: (form) => ({ ...form, weights: { ...form.weights, [variant]: value } }),
      }),
    PickedDefault: ($, { value }) =>
      $.evolve({ form: (form) => ({ ...form, defaultVariant: value }) }),
    PickedStatus: ($, { value }) => $.evolve({ form: (form) => ({ ...form, status: value }) }),
    ToggledKilled: ($, { checked }) => $.evolve({ form: (form) => ({ ...form, killed: checked }) }),
    SubmittedForm: ($) => {
      const decoded = decodeForm($.model.form, $.props.item);
      return Exit.isSuccess(decoded)
        ? $.evolve({ stage: { _tag: "Reviewing", config: decoded.value } })
        : $.evolve({ stage: { _tag: "Editing", problem: String(decoded.cause) } });
    },
    ClickedBackToForm: ($) => $.evolve({ stage: editing }),
    ClickedSave: ($) =>
      $.model.stage._tag === "Reviewing"
        ? $.run(
            SaveFlag.make({
              key: $.props.item.key,
              config: $.model.stage.config,
              expectedVersion: $.props.item.version,
            }),
          )
        : $.model,
    SucceededSaveFlag: ($, { item }) =>
      $.evolve({ stage: editing }).emit(FlagEditorEvents.Saved({ item })),
    ConflictedSaveFlag: ($) => $.evolve({ stage: { _tag: "Conflict" } }),
    FailedSaveFlag: ($, { message }) => $.evolve({ stage: { _tag: "Refused", message } }),
  },
  view: (h, { form, stage }) => {
    const { item } = h.props;
    const field = (label: string, control: View.Content<FlagEditorMessage>) =>
      h.label.class("field").children(h.span.class("field-label").children(label), control);

    const formView = h.form.on("submit", FlagEditorMessage.SubmittedForm()).children(
      field(
        "Description",
        h.textarea
          .value(form.description)
          .attr("rows", "3")
          .on("input", ({ value }) => FlagEditorMessage.UpdatedDescription({ value })),
      ),
      field(
        "Status",
        h.select
          .value(form.status)
          .on("change", ({ value }) => FlagEditorMessage.PickedStatus({ value }))
          .children(
            ExperimentStatus.literals.map((status) =>
              h.option.key(status).attr("value", status).children(status),
            ),
          ),
      ),
      field(
        "Exposure, %",
        h.input
          .attr("inputmode", "numeric")
          .value(form.exposure)
          .on("input", ({ value }) => FlagEditorMessage.UpdatedExposure({ value })),
      ),
      field(
        "Default",
        h.select
          .value(form.defaultVariant)
          .on("change", ({ value }) => FlagEditorMessage.PickedDefault({ value }))
          .children(
            item.variants.map((variant) =>
              h.option.key(variant).attr("value", variant).children(variant),
            ),
          ),
      ),
      h.fieldset.class("weights").children(
        h.legend("Weights"),
        item.variants.map((variant) =>
          h.label
            .key(variant)
            .class("field")
            .children(
              h.span.class("field-label").children(variant),
              h.input
                .attr("inputmode", "numeric")
                .value(form.weights[variant] ?? "")
                .on("input", ({ value }) => FlagEditorMessage.UpdatedWeight({ variant, value })),
            ),
        ),
      ),
      Switch(h, {
        props: { checked: form.killed, name: "killed" },
        onToggle: ({ checked }) => FlagEditorMessage.ToggledKilled({ checked }),
        view: (parts) =>
          h.label
            .class("switch-row")
            .children(
              parts.root(h.button.class("switch")).children(parts.thumb(h.span.class("thumb"))),
              "Kill switch",
            ),
      }),
      stage._tag === "Editing" &&
        stage.problem !== null &&
        h.pre.class("problem").children(stage.problem),
      h.button.attr("type", "submit").class("primary").children("Review changes"),
    );

    switch (stage._tag) {
      case "Editing":
        return h.section.class("editor").children(formView);
      case "Reviewing": {
        const changes = diffConfig(item.config, stage.config);
        return h.section.class("editor").children(
          h.h3("Review"),
          changes.length === 0
            ? h.p("Nothing changed.")
            : h.table
                .class("diff")
                .children(
                  h.thead(h.tr(h.th("Field"), h.th("Before"), h.th("After"))),
                  h.tbody(
                    changes.map((change) =>
                      h.tr
                        .key(change.field)
                        .children(
                          h.td(change.field),
                          h.td.class("before").children(change.before),
                          h.td.class("after").children(change.after),
                        ),
                    ),
                  ),
                ),
          h.div.class("actions").children(
            h.button.on("click", FlagEditorMessage.ClickedBackToForm()).children("Back"),
            h.button
              .class("primary")
              .disabled(changes.length === 0 || h.isRunning(SaveFlag))
              .on("click", FlagEditorMessage.ClickedSave())
              .children(h.isRunning(SaveFlag) ? "Saving…" : "Save"),
          ),
        );
      }
      case "Conflict":
        return h.section
          .class("editor")
          .children(
            h.p
              .class("problem")
              .children("Someone saved this flag after you opened it. Reload to see it."),
          );
      case "Refused":
        return h.section
          .class("editor")
          .children(
            h.p.class("problem").children(stage.message),
            h.button.on("click", FlagEditorMessage.ClickedBackToForm()).children("Back"),
          );
    }
  },
});
