import { Context, Effect, Layer, type Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { KeptShare, PairEnded, PartnerLeft } from "@billet/contracts-http-api/account";

/** Courtesies, never conditions of a request: they cannot fail, and an unreadable one is none. */
export class AccountNotices extends Context.Service<
  AccountNotices,
  {
    /** The partner who ended the user's last pair by leaving, while the user is still unpaired. */
    readonly partnerLeft: (userId: UserId) => Effect.Effect<Option.Option<PartnerLeft>>;
    /** How the partner ended the user's last pair, while the user is still unpaired. */
    readonly pairEnded: (userId: UserId) => Effect.Effect<Option.Option<PairEnded>>;
    /** What the user keeps for their next pair, while unpaired; none when it is nothing. */
    readonly kept: (userId: UserId) => Effect.Effect<Option.Option<KeptShare>>;
  }
>()("@billet/backend-auth/AccountNotices") {
  /** Never has a notice. For tests and for code that only signs people in. */
  static readonly none = Layer.succeed(AccountNotices, {
    partnerLeft: () => Effect.succeedNone,
    pairEnded: () => Effect.succeedNone,
    kept: () => Effect.succeedNone,
  });
}
