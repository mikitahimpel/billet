import {
  analyticsEnabled,
  type AppStatus,
  type StatusMessage,
} from "@billet/contracts-http-api/status";
import { clip, formatInstant } from "../ui/format.ts";

const sameMessage = (a: StatusMessage | undefined, b: StatusMessage | undefined) =>
  (a?.key ?? null) === (b?.key ?? null) && a?.text === b?.text;

/** What one saved status changed against the one before it, or, with no `previous`, every part
 * of it that is not the default. */
export const statusSummary = (status: AppStatus, previous: AppStatus | null): string => {
  const now = status.maintenance;
  const before = previous?.maintenance;
  const parts: Array<string> = [];
  if (before === undefined || now.active !== before.active) {
    parts.push(now.active ? "Maintenance on" : "Maintenance off");
  }
  if (before === undefined ? now.until !== undefined : now.until !== before.until) {
    parts.push(now.until === undefined ? "until cleared" : `until ${formatInstant(now.until)}`);
  }
  if (
    before === undefined ? now.message !== undefined : !sameMessage(now.message, before.message)
  ) {
    parts.push(
      now.message === undefined ? "message removed" : `message “${clip(now.message.text)}”`,
    );
  }
  if (
    previous === null ? status.minVersion !== undefined : status.minVersion !== previous.minVersion
  ) {
    parts.push(
      status.minVersion === undefined ? "min version removed" : `min version ${status.minVersion}`,
    );
  }
  if (
    previous === null ? status.notice !== undefined : !sameMessage(status.notice, previous.notice)
  ) {
    parts.push(
      status.notice === undefined ? "notice removed" : `notice “${clip(status.notice.text)}”`,
    );
  }
  const analytics = analyticsEnabled(status);
  if (previous === null ? !analytics : analytics !== analyticsEnabled(previous)) {
    parts.push(analytics ? "analytics on" : "analytics off");
  }
  return parts.length === 0 ? "Saved with no changes" : parts.join(" · ");
};
