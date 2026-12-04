import { Context, Effect, Layer, Ref } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";

/** One alert, as a module words it. The server knows no names, so the body says "your partner". */
export interface PartnerAlert {
  /** The notification's group on the phone, e.g. `tier-lists`. Kebab-case. */
  readonly thread: string;
  readonly title: string;
  readonly body: string;
  /** A newer alert with the same id replaces an older one still on screen. */
  readonly collapseId: string;
}

/**
 * Sends a module's turn alert ("your turn") to one member's devices: one try, no retry, dead
 * tokens dropped. A module's screen shows the same state on the next open, so a lost alert costs
 * nothing. Never for selling (docs/modules.md).
 */
export class PartnerPush extends Context.Service<
  PartnerPush,
  { readonly alert: (to: UserId, alert: PartnerAlert) => Effect.Effect<void> }
>()("@billet/backend-modules/PartnerPush") {
  /** Sends nothing. */
  static readonly silent = Layer.succeed(PartnerPush, { alert: () => Effect.void });

  /** Keeps what would be sent, for tests. */
  static readonly recording = (sent: Ref.Ref<ReadonlyArray<{ to: UserId; alert: PartnerAlert }>>) =>
    Layer.succeed(PartnerPush, {
      alert: (to, alert) => Ref.update(sent, (all) => [...all, { to, alert }]),
    });
}
