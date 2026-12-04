import { Effect, Layer } from "effect";
import { PartnerPush, type PartnerAlert } from "@billet/backend-modules/partner-push";
import { ProviderTokens, sendApns } from "./apns-client.ts";
import { pushLanes } from "./apns-lanes.ts";
import { dropToken, tokensOf } from "./partner-push-tokens.ts";
import { type Now, systemNow } from "./wall-clock.ts";
import type { WorkerEnv } from "./worker-env.ts";

const alertLane = pushLanes.AlertPush;

const bodyOf = (alert: PartnerAlert): unknown => ({
  aps: {
    alert: { title: alert.title, body: alert.body },
    sound: "default",
    "thread-id": alert.thread,
  },
});

/**
 * One try per device on the alert lane, outside the pair room: a module's turn alert needs no
 * delivery ledger, since its screen shows the same state on the next open. Without an APNs key
 * (local, tests) nothing is sent. A failure is logged with the thread only, never the token.
 */
export const PartnerPushLive = (env: WorkerEnv, now: Now = systemNow): Layer.Layer<PartnerPush> => {
  const key = env.APNS_KEY;
  const keyId = env.APNS_KEY_ID;
  if (!key || !keyId) return PartnerPush.silent;
  const credentials = { key, keyId };
  const providerTokens = new ProviderTokens(() => Math.floor(now() / 1000));

  const sendAll = async (to: string, alert: PartnerAlert) => {
    const tokens = await tokensOf(env.DB, to, alertLane.kind);
    const body = bodyOf(alert);
    await Promise.all(
      tokens.map(async ({ token, environment }) => {
        const push = {
          token,
          environment,
          pushType: alertLane.pushType,
          body,
          collapseId: alert.collapseId,
        };
        const result = await sendApns(push, credentials, providerTokens);
        if (result._tag === "Unregistered") await dropToken(env.DB, token, alertLane.kind);
      }),
    );
  };

  return Layer.succeed(PartnerPush, {
    alert: (to, alert) =>
      Effect.tryPromise(() => sendAll(to, alert)).pipe(
        Effect.catchCause(() => Effect.logWarning("partner push failed", { thread: alert.thread })),
      ),
  });
};
