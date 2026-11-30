import { Command, Router, UiSchema } from "@effect/ui";
import { Html, HtmlFiles } from "@effect/ui/html";
import { ShopCatalogItem, ShopRarity } from "@billet/contracts-domain/shop-catalog";
import { Effect, Result, Schema } from "effect";
import { HttpClient } from "effect/http";
import { ReloadPanel } from "../flags/flags-api.ts";
import { AdminRoute } from "../routes.ts";
import { Badge } from "../ui/badge.ts";
import { Dialog } from "../ui/dialog.ts";
import { Banner, Card, Field } from "../ui/field.ts";
import { relativeTime } from "../ui/time.ts";
import { Toast, ToastRegion, toastTimer } from "../ui/toast.ts";
import {
  AdminShopItem,
  createShopItem,
  saveShopItem,
  type ShopSaveOutcome,
  ShopTag,
  shopArtUrl,
  uploadShopArt,
  type UploadOutcome,
} from "./shop-api.ts";
import {
  AssetSource,
  formOf,
  RARITIES,
  readShopForm,
  SHOP_KINDS,
  SHOP_SECTIONS,
  ShopItemForm,
} from "./shop-form.ts";

const TextField = Schema.Literals([
  "id",
  "name",
  "blurb",
  "kind",
  "section",
  "mood",
  "minBuild",
  "bundledId",
  "price",
  "salePrice",
  "saleFrom",
  "saleUntil",
  "dealPercent",
  "dealOrder",
]);
type TextField = typeof TextField.Type;

const SwitchField = Schema.Literals(["plus", "isNew", "saleOn", "dealOn", "active"]);
type SwitchField = typeof SwitchField.Type;

const Problem = Schema.Struct({ path: Schema.String, message: Schema.String });

const SaveFailure = Schema.Union([
  Schema.TaggedStruct("Conflict", {}),
  Schema.TaggedStruct("Exists", {}),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);
type SaveFailure = typeof SaveFailure.Type;

const UploadResult = Schema.Union([
  Schema.TaggedStruct("Uploaded", { key: Schema.String }),
  Schema.TaggedStruct("Refused", { message: Schema.String }),
  Schema.TaggedStruct("Failed", { status: Schema.Number }),
]);

/** Being edited (with what the last try found), confirming a deactivation, or behind a newer
 * save by someone else. */
const EditorStage = Schema.Union([
  Schema.TaggedStruct("Editing", {
    problems: Schema.Array(Problem),
    notice: Schema.NullOr(Schema.String),
  }),
  Schema.TaggedStruct("ConfirmingDeactivate", { item: ShopCatalogItem }),
  Schema.TaggedStruct("Conflict", {}),
]);
type EditorStage = typeof EditorStage.Type;

export const ShopEditorMessage = UiSchema.TaggedEnum({
  UpdatedText: { field: TextField, value: Schema.String },
  ToggledSwitch: { field: SwitchField, checked: Schema.Boolean },
  PickedRarity: { value: ShopRarity },
  PickedSource: { value: AssetSource },
  ChoseFile: { file: Schema.instanceOf(File) },
  ChoseNoFile: {},
  CompletedUpload: { result: UploadResult },
  SubmittedForm: {},
  ClickedCancelConfirm: {},
  ClickedConfirm: {},
  SucceededSave: { saved: AdminShopItem, created: Schema.Boolean },
  FailedSave: { failure: SaveFailure },
  ClickedLoadLatest: {},
  ClickedDiscard: {},
  ClickedDismissToast: {},
  ExpiredToast: { id: Schema.Number },
});

export class UploadShopArt extends Command.Service<UploadShopArt>()("admin/UploadShopArt", {
  args: { file: Schema.instanceOf(File) },
  success: ShopEditorMessage,
  mode: "switch",
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ file }) =>
        HtmlFiles.readAsBytes(file).pipe(
          Effect.flatMap((bytes) => uploadShopArt(client, bytes, file.type)),
          Effect.orElseSucceed((): UploadOutcome => ({
            _tag: "Refused",
            message: "Couldn't read that file.",
          })),
          Effect.map((result) => ShopEditorMessage.CompletedUpload({ result })),
        );
    }),
  );
}

export class SaveShopItem extends Command.Service<SaveShopItem>()("admin/SaveShopItem", {
  args: {
    item: ShopCatalogItem,
    active: Schema.Boolean,
    /** Null creates the item. */
    expectedVersion: Schema.NullOr(Schema.Int),
  },
  success: ShopEditorMessage,
  mode: "switch",
  invalidates: () => [ShopTag],
}) {
  static readonly layer = this.toLayer(
    Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return ({ item, active, expectedVersion }) =>
        (expectedVersion === null
          ? createShopItem(client, item, active)
          : saveShopItem(client, item, active, expectedVersion)
        ).pipe(
          Effect.map((outcome: ShopSaveOutcome) =>
            outcome._tag === "Saved"
              ? ShopEditorMessage.SucceededSave({
                  saved: outcome.saved,
                  created: expectedVersion === null,
                })
              : ShopEditorMessage.FailedSave({ failure: outcome }),
          ),
        );
    }),
  );
}

const ToastTimer = Command.make("ShopItemToastTimer", { args: { id: Schema.Number } }, ({ id }) =>
  toastTimer(ShopEditorMessage.ExpiredToast({ id })),
);

const ShopEditorDef = Html.component({
  name: "ShopEditor",
  props: Schema.Struct({
    /** The item as last loaded, or null for a new one. */
    saved: Schema.NullOr(AdminShopItem),
    /** The form a new item starts from; the defaults depend on the other items. */
    start: ShopItemForm,
    sortOrder: Schema.Int,
    now: Schema.Number,
  }),
  /** `base` is what the form saves against. It follows the props only through a save, "Load
   * latest" or "Discard edits", so a reload never drops what is typed. */
  model: Schema.Struct({
    base: Schema.NullOr(AdminShopItem),
    form: ShopItemForm,
    stage: EditorStage,
    uploadNote: Schema.NullOr(Schema.String),
    toast: Schema.NullOr(Toast),
    toastCount: Schema.Number,
  }),
  message: ShopEditorMessage,
});

const editing: EditorStage = { _tag: "Editing", problems: [], notice: null };

const failureNotice = (failure: Exclude<SaveFailure, { _tag: "Conflict" }>): string => {
  switch (failure._tag) {
    case "Exists":
      return "An item with this id exists; ids are never reused.";
    case "Refused":
      return failure.message;
    case "Failed":
      if (failure.status === 403) return "Not authorised through Cloudflare Access.";
      if (failure.status === 404) return "No such item any more.";
      if (failure.status === 0) return "The Worker did not answer. Nothing was saved; try again.";
      return "The server couldn't save the item (D1 may be down). Try again in a minute.";
  }
};

const uploadNoteOf = (result: typeof UploadResult.Type): string | null => {
  switch (result._tag) {
    case "Uploaded":
      return null;
    case "Refused":
      return result.message;
    case "Failed":
      return result.status === 0
        ? "The Worker did not answer. Try the upload again."
        : "The server couldn't store the picture. Try again in a minute.";
  }
};

const startOf = (saved: AdminShopItem | null, start: ShopItemForm) =>
  saved === null ? start : formOf(saved);

/** A text field's control, reporting each keystroke under the field's name. */
const textInput = ShopEditorDef.fragment(
  (
    h,
    field: TextField,
    value: string,
    options: {
      readonly type?: string;
      readonly mono?: boolean;
      readonly list?: string;
      readonly attrs?: Readonly<Record<string, string>>;
      readonly invalid: boolean;
      readonly disabled?: boolean;
    },
  ) =>
    h.input
      .class("input", options.mono === true && "mono")
      .attrs({
        type: options.type ?? "text",
        autocomplete: "off",
        "aria-invalid": options.invalid ? "true" : "false",
        ...(options.list === undefined ? {} : { list: options.list }),
        ...(options.mono === true ? { spellcheck: "false" } : {}),
        ...options.attrs,
      })
      .disabled(options.disabled === true)
      .value(value)
      .on("input", ({ value: typed }) => ShopEditorMessage.UpdatedText({ field, value: typed })),
);

const checkbox = ShopEditorDef.fragment((h, field: SwitchField, checked: boolean, label: string) =>
  h.label.class("check").children(
    h.input
      .attr("type", "checkbox")
      .checked(checked)
      .on("change", ({ checked: now }) => ShopEditorMessage.ToggledSwitch({ field, checked: now })),
    h.span.children(label),
  ),
);
export const ShopEditor = ShopEditorDef.make({
  init: ($) => ({
    base: $.props.saved,
    form: startOf($.props.saved, $.props.start),
    stage: editing,
    uploadNote: null,
    toast: null,
    toastCount: 0,
  }),
  update: {
    UpdatedText: ($, { field, value }) =>
      $.evolve({ form: (form) => ({ ...form, [field]: value }), stage: editing }),
    ToggledSwitch: ($, { field, checked }) =>
      $.evolve({ form: (form) => ({ ...form, [field]: checked }), stage: editing }),
    PickedRarity: ($, { value }) =>
      $.evolve({ form: (form) => ({ ...form, rarity: value }), stage: editing }),
    PickedSource: ($, { value }) =>
      $.evolve({ form: (form) => ({ ...form, source: value }), stage: editing }),
    ChoseFile: ($, { file }) => $.evolve({ uploadNote: null }).run(UploadShopArt.make({ file })),
    ChoseNoFile: ($) => $.model,
    CompletedUpload: ($, { result }) =>
      result._tag === "Uploaded"
        ? $.evolve({
            form: (form) => ({ ...form, source: "Picture", picture: result.key }),
            uploadNote: null,
            stage: editing,
          })
        : $.evolve({ uploadNote: uploadNoteOf(result) }),
    SubmittedForm: ($) => {
      const { base, form } = $.model;
      const read = readShopForm(form, base?.item.sortOrder ?? $.props.sortOrder, base);
      if (Result.isFailure(read)) {
        return $.evolve({ stage: { _tag: "Editing", problems: read.failure, notice: null } });
      }
      if (base !== null && base.active && !form.active) {
        return $.evolve({ stage: { _tag: "ConfirmingDeactivate", item: read.success } });
      }
      return $.evolve({ stage: editing }).run(
        SaveShopItem.make({
          item: read.success,
          active: form.active,
          expectedVersion: base?.version ?? null,
        }),
      );
    },
    ClickedCancelConfirm: ($) => $.evolve({ stage: editing }),
    ClickedConfirm: ($) =>
      $.model.stage._tag === "ConfirmingDeactivate" && $.model.base !== null
        ? $.run(
            SaveShopItem.make({
              item: $.model.stage.item,
              active: false,
              expectedVersion: $.model.base.version,
            }),
          )
        : $.model,
    SucceededSave: ($, { saved, created }) => {
      if (created) {
        const route = AdminRoute.ShopItem({ params: { id: saved.item.id } });
        return $.run(Router.push(AdminRoute, route).pipe(Command.asNoop));
      }
      const id = $.model.toastCount + 1;
      return $.evolve({
        base: saved,
        form: formOf(saved),
        stage: editing,
        uploadNote: null,
        toastCount: id,
        toast: { id, tone: "good", title: `Saved v${saved.version}`, detail: saved.item.name },
      }).run(ToastTimer.make({ id }));
    },
    FailedSave: ($, { failure }) =>
      failure._tag === "Conflict"
        ? $.evolve({ stage: { _tag: "Conflict" } }).run(ReloadPanel.make())
        : $.evolve({ stage: { _tag: "Editing", problems: [], notice: failureNotice(failure) } }),
    ClickedLoadLatest: ($) =>
      $.evolve({
        base: $.props.saved,
        form: startOf($.props.saved, $.props.start),
        stage: editing,
      }),
    ClickedDiscard: ($) =>
      $.evolve({
        base: $.props.saved,
        form: startOf($.props.saved, $.props.start),
        stage: editing,
        uploadNote: null,
      }),
    ClickedDismissToast: ($) => $.evolve({ toast: null }),
    ExpiredToast: ($, { id }) => ($.model.toast?.id === id ? $.evolve({ toast: null }) : $.model),
  },
  view: (h, { base, form, stage, uploadNote, toast }) => {
    const { now, saved: live } = h.props;
    const isNew = base === null;
    const saving = h.isRunning(SaveShopItem);
    const uploading = h.isRunning(UploadShopArt);
    const problems = stage._tag === "Editing" ? stage.problems : [];
    const problemAt = (...paths: ReadonlyArray<string>) =>
      problems.find((problem) =>
        paths.some((path) => problem.path === path || problem.path.startsWith(`${path}.`)),
      )?.message;
    const invalid = (...paths: ReadonlyArray<string>) => problemAt(...paths) !== undefined;
    const rule = problems.find((problem) => problem.path === "")?.message;
    const dirty = JSON.stringify(form) !== JSON.stringify(startOf(base, h.props.start));

    const notice =
      stage._tag === "Conflict"
        ? Banner(h, {
            tone: "warn",
            children: [
              h.p.children("Someone changed this item meanwhile. Load the latest and edit again."),
              h.button
                .attr("type", "button")
                .class("button", "small")
                .on("click", ShopEditorMessage.ClickedLoadLatest())
                .children("Load latest"),
            ],
          })
        : stage._tag === "Editing" && stage.notice !== null
          ? Banner(h, { tone: "bad", children: [h.p.children(stage.notice)] })
          : rule !== undefined
            ? Banner(h, { tone: "bad", children: [h.p.children(rule)] })
            : problems.length > 0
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

    const itemCard = Card(h, {
      title: "Item",
      children: [
        h.div.class("fields").children(
          Field(h, {
            label: "Id",
            hint: isNew
              ? "Lower-case words joined by hyphens. Never reused. An ink's id starts with ink-."
              : "An id never changes.",
            problem: problemAt("id"),
            children: [
              textInput(h, "id", form.id, {
                mono: true,
                invalid: invalid("id"),
                disabled: !isNew,
                attrs: { placeholder: "armchair", maxlength: "40" },
              }),
            ],
          }),
          Field(h, {
            label: "Name",
            hint: "{cat} is replaced by the cat's name.",
            problem: problemAt("name"),
            children: [
              textInput(h, "name", form.name, {
                invalid: invalid("name"),
                attrs: { maxlength: "60" },
              }),
            ],
          }),
        ),
        Field(h, {
          label: "Blurb",
          hint: "One line under the name.",
          problem: problemAt("blurb"),
          children: [
            h.textarea
              .class("textarea")
              .attr("rows", "2")
              .attr("maxlength", "160")
              .attr("aria-invalid", invalid("blurb") ? "true" : "false")
              .value(form.blurb)
              .on("input", ({ value }) => ShopEditorMessage.UpdatedText({ field: "blurb", value })),
          ],
        }),
        h.div.class("fields").children(
          Field(h, {
            label: "Kind",
            hint: "What the app does with it. The app skips a kind it does not know.",
            problem: problemAt("kind"),
            children: [
              textInput(h, "kind", form.kind, {
                mono: true,
                list: "shop-kinds",
                invalid: invalid("kind"),
              }),
            ],
          }),
          Field(h, {
            label: "Shelf",
            hint: "Where it is listed.",
            problem: problemAt("section"),
            children: [
              textInput(h, "section", form.section, {
                mono: true,
                list: "shop-sections",
                invalid: invalid("section"),
              }),
            ],
          }),
          Field(h, {
            label: "Rarity",
            children: [
              h.select
                .class("select")
                .value(form.rarity)
                .on("change", ({ value }) => {
                  const rarity = RARITIES.find((candidate) => candidate === value) ?? "common";
                  return ShopEditorMessage.PickedRarity({ value: rarity });
                })
                .children(RARITIES.map((r) => h.option.key(r).attr("value", r).children(r))),
            ],
          }),
          Field(h, {
            label: "Mood",
            hint: "The mood chip it nudges, e.g. Curious. Blank for none.",
            problem: problemAt("mood"),
            children: [
              textInput(h, "mood", form.mood, {
                invalid: invalid("mood"),
                attrs: { maxlength: "20" },
              }),
            ],
          }),
          Field(h, {
            label: "Minimum build",
            hint: "The first app build that shows it. Blank for every build.",
            problem: problemAt("minBuild"),
            children: [
              textInput(h, "minBuild", form.minBuild, {
                type: "number",
                invalid: invalid("minBuild"),
                attrs: { min: "1", step: "1" },
              }),
            ],
          }),
        ),
        h.div
          .class("checks")
          .children(
            checkbox(h, "plus", form.plus, "Billet Plus only"),
            checkbox(h, "isNew", form.isNew, "Show a New badge"),
          ),
        h.datalist
          .attr("id", "shop-kinds")
          .children(SHOP_KINDS.map((kind) => h.option.key(kind).attr("value", kind))),
        h.datalist
          .attr("id", "shop-sections")
          .children(SHOP_SECTIONS.map((section) => h.option.key(section).attr("value", section))),
      ],
    });

    const pictureCard = Card(h, {
      title: "Picture",
      children: [
        Field(h, {
          label: "Source",
          children: [
            h.select
              .class("select")
              .value(form.source)
              .on("change", ({ value }) =>
                ShopEditorMessage.PickedSource({
                  value: value === "Picture" ? "Picture" : "Bundled",
                }),
              )
              .children(
                h.option.attr("value", "Bundled").children("Bundled in the app"),
                h.option.attr("value", "Picture").children("Uploaded picture"),
              ),
          ],
        }),
        form.source === "Bundled"
          ? Field(h, {
              label: "Bundled asset id",
              hint: "The 3D model or image id the app already bundles. The app skips the item if it has none.",
              problem: problemAt("asset.id", "asset"),
              children: [
                textInput(h, "bundledId", form.bundledId, {
                  mono: true,
                  invalid: invalid("asset.id"),
                }),
              ],
            })
          : h.div.class("picture").children(
              form.picture === ""
                ? h.div.class("picture-empty").children("No picture uploaded.")
                : h.img
                    .class("picture-preview")
                    .attr("src", shopArtUrl(form.picture))
                    .attr("alt", `Picture for ${form.name === "" ? "this item" : form.name}`),
              Field(h, {
                label: "Upload",
                hint: "WebP, PNG or JPEG, at most 1 MiB.",
                problem: uploadNote ?? problemAt("asset.key"),
                children: [
                  h.input
                    .class("input", "file")
                    .attr("type", "file")
                    .attr("accept", "image/webp,image/png,image/jpeg")
                    .disabled(uploading)
                    .value("")
                    .on("change", ({ files }) => {
                      const file = files[0];
                      return file === undefined
                        ? ShopEditorMessage.ChoseNoFile()
                        : ShopEditorMessage.ChoseFile({ file });
                    }),
                ],
              }),
              h.p
                .class("field-hint")
                .attr("aria-live", "polite")
                .children(
                  uploading
                    ? "Uploading…"
                    : form.picture === ""
                      ? ""
                      : `${form.picture === (base?.item.asset._tag === "Picture" ? base.item.asset.key : "") ? "Current" : "Uploaded"}: ${form.picture}`,
                ),
            ),
      ],
    });

    const priceCard = Card(h, {
      title: "Price",
      children: [
        Field(h, {
          label: "Price (coins)",
          hint: "The server charges this price, never what the app shows. An order is refused if the price rose after the buyer saw it.",
          problem: problemAt("price"),
          children: [
            textInput(h, "price", form.price, {
              type: "number",
              invalid: invalid("price"),
              attrs: { min: "0", max: "100000", step: "1" },
            }),
          ],
        }),
        checkbox(h, "saleOn", form.saleOn, "On sale"),
        form.saleOn &&
          h.div.class("fields").children(
            Field(h, {
              label: "Sale price",
              problem: problemAt("sale.price"),
              children: [
                textInput(h, "salePrice", form.salePrice, {
                  type: "number",
                  invalid: invalid("sale.price"),
                  attrs: { min: "0", step: "1" },
                }),
              ],
            }),
            Field(h, {
              label: "Sale starts",
              hint: "Your local time.",
              problem: problemAt("sale.from"),
              children: [
                textInput(h, "saleFrom", form.saleFrom, {
                  type: "datetime-local",
                  invalid: invalid("sale.from"),
                }),
              ],
            }),
            Field(h, {
              label: "Sale ends",
              hint: "Your local time.",
              problem: problemAt("sale.until"),
              children: [
                textInput(h, "saleUntil", form.saleUntil, {
                  type: "datetime-local",
                  invalid: invalid("sale.until"),
                }),
              ],
            }),
          ),
        checkbox(h, "dealOn", form.dealOn, "In the daily deals draw"),
        form.dealOn &&
          h.div.class("fields").children(
            Field(h, {
              label: "Discount (%)",
              problem: problemAt("deal.discount"),
              children: [
                textInput(h, "dealPercent", form.dealPercent, {
                  type: "number",
                  invalid: invalid("deal.discount"),
                  attrs: { min: "1", max: "99", step: "1" },
                }),
              ],
            }),
            Field(h, {
              label: "Draw order",
              hint: "The draw is a function of this order: moving an item changes which deals pairs draw.",
              problem: problemAt("deal.order"),
              children: [
                textInput(h, "dealOrder", form.dealOrder, {
                  type: "number",
                  invalid: invalid("deal.order"),
                  attrs: { step: "1" },
                }),
              ],
            }),
          ),
      ],
    });

    const stateCard = Card(h, {
      title: "State",
      children: [
        h.label.class("switch").children(
          h.input
            .attr("type", "checkbox")
            .attr("role", "switch")
            .checked(form.active)
            .on("change", ({ checked }) =>
              ShopEditorMessage.ToggledSwitch({ field: "active", checked }),
            ),
          h.span
            .class("switch-text")
            .children(
              h.span.children("Active (for sale)"),
              h.span
                .class("field-hint")
                .children("Inactive: gone from the shop at once; pairs that own it keep it."),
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
            : live !== null &&
                h.span
                  .class("faint")
                  .children(
                    `v${live.version} · changed ${relativeTime(live.updatedAt, now)} by ${live.updatedBy}`,
                  ),
        ),
      h.div.class("actions").children(
        isNew
          ? h.a
              .class("button", "ghost")
              .attr("href", AdminRoute.print(AdminRoute.Shop()))
              .children("Cancel")
          : h.button
              .attr("type", "button")
              .class("button", "ghost")
              .disabled(!dirty)
              .on("click", ShopEditorMessage.ClickedDiscard())
              .children("Discard edits"),
        h.button
          .attr("type", "submit")
          .class("button", "primary")
          .disabled(saving || uploading)
          .children(
            saving && h.span.class("spinner").attr("aria-hidden", "true"),
            isNew ? "Create item" : `Save v${(base?.version ?? 0) + 1}`,
          ),
      ),
    );

    const confirming = stage._tag === "ConfirmingDeactivate" ? stage.item : null;
    const confirm = Dialog(h, {
      open: confirming !== null,
      title: `Make ${confirming?.name ?? ""} inactive?`,
      description: "It leaves the shop at once. Pairs that own it keep it.",
      onCancel: ShopEditorMessage.ClickedCancelConfirm(),
      body: [],
      footer: [
        h.button
          .attr("type", "button")
          .class("button")
          .on("click", ShopEditorMessage.ClickedCancelConfirm())
          .children("Cancel"),
        h.button
          .attr("type", "button")
          .class("button", "danger")
          .disabled(saving)
          .on("click", ShopEditorMessage.ClickedConfirm())
          .children(saving && h.span.class("spinner").attr("aria-hidden", "true"), "Make inactive"),
      ],
    });

    return h.div.children(
      h.form
        .class("editor", "shop-form")
        .attr("aria-label", isNew ? "New item" : "Item")
        .attr("novalidate", "")
        .on("submit", ShopEditorMessage.SubmittedForm())
        .children(notice, itemCard, pictureCard, priceCard, stateCard, saveBar, confirm),
      ToastRegion(h, { toast, onDismiss: ShopEditorMessage.ClickedDismissToast() }),
    );
  },
});
