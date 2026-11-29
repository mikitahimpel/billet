import type { Html } from "@effect/ui/html";
import type { AppStatus } from "@billet/contracts-http-api/status";

const DEFAULT_MESSAGE = "billet is resting for a little while.";
const backAround = new Intl.DateTimeFormat("en-GB", { hour: "2-digit", minute: "2-digit" });

/** Roughly how the iOS app's MaintenanceView, or its notice, shows this status. */
export const PhonePreview = <M>(h: Html.H<M>, options: { readonly status: AppStatus }) => {
  const { maintenance, notice, minVersion } = options.status;
  const screen = maintenance.active
    ? h.div
        .class("phone-card")
        .children(
          h.strong.children(maintenance.message?.text ?? DEFAULT_MESSAGE),
          maintenance.until !== undefined &&
            h.span
              .class("phone-gold")
              .children(`Back around ${backAround.format(Date.parse(maintenance.until))}`),
          h.span.children(
            "Your notes are safe here, and anything you send waits until billet is back.",
          ),
          h.span.class("phone-button").children("Read your notes"),
        )
    : notice !== undefined && h.div.class("phone-notice").children(notice.text);
  return h.aside
    .class("preview")
    .attr("aria-label", "Preview")
    .children(
      h.p
        .class("preview-label")
        .children(maintenance.active ? "In the app: the maintenance screen" : "In the app"),
      h.div
        .class("phone", maintenance.active && "resting")
        .attr("aria-hidden", "true")
        .children(screen),
      h.p
        .class("field-hint")
        .children(
          minVersion === undefined
            ? "No minimum build."
            : `Builds older than ${minVersion} see only “Update billet”.`,
        ),
    );
};
