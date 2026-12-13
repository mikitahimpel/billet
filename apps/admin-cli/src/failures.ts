import { CliError } from "effect/cli";

const ACCESS_REFUSED = new Set([302, 401, 403]);

const statusOf = (error: unknown): number | undefined => {
  if (typeof error !== "object" || error === null || !("reason" in error)) return undefined;
  const { reason } = error as { readonly reason: unknown };
  if (typeof reason !== "object" || reason === null || !("response" in reason)) return undefined;
  const { response } = reason as { readonly response: { readonly status?: unknown } };
  return typeof response.status === "number" ? response.status : undefined;
};

const tagOf = (error: unknown): string =>
  typeof error === "object" && error !== null && "_tag" in error ? String(error._tag) : "";

/** One plain sentence for whoever ran the command; the details stay out of it. */
export const failureText = (error: unknown): string => {
  switch (tagOf(error)) {
    case "NotFound":
      return "Not found.";
    case "Unavailable":
      return "The Worker couldn't read its data (D1 may be down). Try again in a minute.";
    case "Refused":
      return String((error as { readonly message: unknown }).message);
    case "SchemaError":
      return `The request or the answer doesn't fit the contract: ${String(error)}`;
  }
  const status = statusOf(error);
  if (status !== undefined && ACCESS_REFUSED.has(status)) {
    return `Cloudflare Access refused the request (HTTP ${status}). Sign in again, or check the service token.`;
  }
  if (status !== undefined) return `The Worker answered HTTP ${status}.`;
  return "Can't reach the Worker.";
};

export const asUserError = (error: unknown) =>
  new CliError.UserError({ cause: error, userMessage: failureText(error) });
