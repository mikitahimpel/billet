import { Effect, Layer } from "effect";
import { Metrics } from "@billet/backend-metrics/metrics";
import { inviteLinkWebDetail } from "@billet/contracts-domain/metrics";
import { analyticsEnabled } from "@billet/contracts-http-api/status";
import { codeOfInviteLink, isInviteLinkPath } from "./app-links.ts";
import { readServedStatus } from "./app-status-live.ts";
import { MetricsRepositoryLive } from "./metrics-repository-live.ts";
import type { WorkerEnv } from "./worker-env.ts";

// Messages, Slack and the like fetch the page to draw the link's preview: no person opened it.
const previewAgent = /bot|facebookexternalhit|preview|crawler|spider|whatsapp|slack|discord/i;

/** A person's browser loading a well-formed invite link's page. */
export const opensInvitePage = (request: Request): boolean => {
  if (request.method !== "GET") return false;
  const { pathname } = new URL(request.url);
  if (!isInviteLinkPath(pathname) || codeOfInviteLink(pathname) === undefined) return false;
  return !previewAgent.test(request.headers.get("user-agent") ?? "");
};

/**
 * `InviteLinkOpened` `web`, in `event_details` only: no person, pair or code. The page is what a
 * phone without Ourio sees, so this against the app's `app` and `after-install` shows where
 * invites are lost. Never fails.
 */
export const countInvitePage = async (env: WorkerEnv): Promise<void> => {
  const status = await readServedStatus(env.STATUS);
  if (!analyticsEnabled(status)) return;
  await Effect.runPromise(
    Effect.gen(function* () {
      const metrics = yield* Metrics;
      yield* metrics.recordDetail("InviteLinkOpened", inviteLinkWebDetail);
    }).pipe(Effect.provide(Metrics.layer.pipe(Layer.provide(MetricsRepositoryLive(env.DB))))),
  ).catch(() => undefined);
};
