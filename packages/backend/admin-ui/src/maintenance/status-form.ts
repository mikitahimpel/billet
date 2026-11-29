import { analyticsEnabled, AppStatus } from "@billet/contracts-http-api/status";
import { Result, Schema, SchemaParser } from "effect";
import { type Problem, problemsOf } from "../ui/schema-problems.ts";

/** The form as typed: every field a string or a switch, read into an `AppStatus` on submit. */
export const StatusForm = Schema.Struct({
  active: Schema.Boolean,
  messageKey: Schema.String,
  messageText: Schema.String,
  /** A `datetime-local` value in the reader's zone, or "". */
  until: Schema.String,
  minVersion: Schema.String,
  noticeKey: Schema.String,
  noticeText: Schema.String,
  analytics: Schema.Boolean,
});
export type StatusForm = typeof StatusForm.Type;

const DEFAULT_MESSAGE_KEY = "maintenance.default";
const DEFAULT_NOTICE_KEY = "notice.default";

const pad = (value: number) => String(value).padStart(2, "0");

/** A UTC instant as the value of a `datetime-local` input, in the reader's zone. */
export const toLocalInput = (iso: string): string => {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return "";
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
};

/** A `datetime-local` value, read in the reader's zone, as `YYYY-MM-DDTHH:MM:SSZ`. */
export const fromLocalInput = (value: string): string | undefined => {
  if (value === "") return undefined;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return undefined;
  return date.toISOString().replace(/\.\d{3}Z$/, "Z");
};

export const formOf = (status: AppStatus): StatusForm => ({
  active: status.maintenance.active,
  messageKey: status.maintenance.message?.key ?? DEFAULT_MESSAGE_KEY,
  messageText: status.maintenance.message?.text ?? "",
  until: status.maintenance.until === undefined ? "" : toLocalInput(status.maintenance.until),
  minVersion: status.minVersion ?? "",
  noticeKey: status.notice?.key ?? DEFAULT_NOTICE_KEY,
  noticeText: status.notice?.text ?? "",
  analytics: analyticsEnabled(status),
});

/** The status the form describes, before it is checked. A blank text sends no message, and an
 * untouched "back around" keeps the saved instant to the second rather than the minute shown. */
export const draftOf = (form: StatusForm, saved: AppStatus): unknown => {
  const untilUntouched = form.until === formOf(saved).until;
  const until = untilUntouched ? saved.maintenance.until : fromLocalInput(form.until);
  const messageText = form.messageText.trim();
  const noticeText = form.noticeText.trim();
  const minVersion = form.minVersion.trim();
  return {
    maintenance: {
      active: form.active,
      ...(messageText === ""
        ? {}
        : { message: { key: form.messageKey.trim(), text: messageText } }),
      ...(until === undefined ? {} : { until }),
    },
    ...(minVersion === "" ? {} : { minVersion }),
    ...(noticeText === "" ? {} : { notice: { key: form.noticeKey.trim(), text: noticeText } }),
    ...(form.analytics ? {} : { analytics: { enabled: false } }),
  };
};

const decode = SchemaParser.decodeUnknownResult(AppStatus);

/** The form as an `AppStatus`, or one problem per field, at the Schema's paths. */
export const readForm = (
  form: StatusForm,
  saved: AppStatus,
): Result.Result<AppStatus, ReadonlyArray<Problem>> =>
  Result.mapError(decode(draftOf(form, saved), { errors: "all" }), problemsOf);

/** What a save will do that needs a confirmation first: a maintenance switch, or analytics off. */
export interface Weighty {
  readonly turnOn: boolean;
  readonly turnOff: boolean;
  readonly analyticsOff: boolean;
}

export const weightOf = (saved: AppStatus, next: AppStatus): Weighty => {
  const switched = next.maintenance.active !== saved.maintenance.active;
  return {
    turnOn: switched && next.maintenance.active,
    turnOff: switched && !next.maintenance.active,
    analyticsOff: analyticsEnabled(saved) && !analyticsEnabled(next),
  };
};

export const needsConfirmation = (weight: Weighty) =>
  weight.turnOn || weight.turnOff || weight.analyticsOff;

/** "Turn maintenance on for everyone and turn product analytics off?" */
export const confirmTitle = (weight: Weighty): string => {
  const parts = [
    weight.turnOn ? "turn maintenance on for everyone" : null,
    weight.turnOff ? "turn maintenance off" : null,
    weight.analyticsOff ? "turn product analytics off" : null,
  ].filter((part): part is string => part !== null);
  const text = parts.join(" and ");
  return `${text.charAt(0).toUpperCase()}${text.slice(1)}?`;
};

export const confirmLabel = (weight: Weighty): string => {
  if ((weight.turnOn || weight.turnOff) && weight.analyticsOff) return "Save both";
  if (weight.turnOn) return "Turn maintenance on";
  if (weight.turnOff) return "Turn it off";
  return "Turn analytics off";
};

/** The headline over the form: where the service is, and where the edits would take it. */
export const stateTitle = (saved: AppStatus, form: StatusForm): string => {
  if (form.active)
    return saved.maintenance.active ? "Maintenance is on" : "Maintenance will turn on";
  return saved.maintenance.active ? "Maintenance will turn off" : "Running normally";
};

export const analyticsState = (saved: AppStatus, form: StatusForm): string => {
  const wasOn = analyticsEnabled(saved);
  if (form.analytics === wasOn) return wasOn ? "On" : "Off";
  return form.analytics ? "Will turn on" : "Will turn off";
};

/** The toast after a save. */
export const savedText = (status: AppStatus): string => {
  if (status.maintenance.active) return "Saved. Maintenance is on.";
  return analyticsEnabled(status) ? "Saved." : "Saved. Product analytics is off.";
};
