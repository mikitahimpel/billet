import { Schema } from "effect";

/** Any answer but the one expected: the page says "couldn't load" and never shows the body. */
export class AdminApiError extends Schema.TaggedError<AdminApiError>()("AdminApiError", {
  status: Schema.Number,
}) {}

const NO_ANSWER = 0;
const HTTP_FORBIDDEN = 403;
const HTTP_NOT_FOUND = 404;
const HTTP_UNAVAILABLE = 503;

/** Why a write failed, by the Worker's status, for a write that changed nothing. */
export const writeFailureText = (status: number): string => {
  switch (status) {
    case NO_ANSWER:
      return "Can't reach the server. Nothing changed; try again.";
    case HTTP_FORBIDDEN:
      return "Not authorised through Cloudflare Access. Sign in again; nothing changed.";
    case HTTP_NOT_FOUND:
      return "Not found. Nothing changed.";
    case HTTP_UNAVAILABLE:
      return "The server couldn't read its data (D1 may be down). Nothing changed; try again in a minute.";
    default:
      return `The Worker refused it (HTTP ${status}). Nothing changed.`;
  }
};
