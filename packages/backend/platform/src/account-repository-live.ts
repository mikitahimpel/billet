import { Effect, Layer, Option, Schema } from "effect";
import { AccountUnavailable } from "@billet/backend-account/account-error";
import { AccountRepository } from "@billet/backend-account/account-repository";
import { AccountNotices } from "@billet/backend-auth/account-notices";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { type PairEndedReason, PartnerLeftReason } from "@billet/contracts-http-api/account";
import { spanMethods } from "@billet/backend-observability/span-methods";

/** `unpaired` covers a block too, which the notice never tells apart. */
const StoredNoticeReason = Schema.Literals(["account-deleted", "unpaired"]);

/** A test fails if the table's columns differ. */
export const StoredPartnerNotice = Schema.Struct({
  userId: UserId,
  reason: StoredNoticeReason,
  at: EpochMillis,
});

const decodePairIds = Schema.decodeUnknownEffect(Schema.Array(PairId));
const decodeNotice = Schema.decodeUnknownOption(
  Schema.Struct({ reason: PartnerLeftReason, at: EpochMillis }),
);
const decodeStoredNotice = Schema.decodeUnknownOption(
  Schema.Struct({ reason: StoredNoticeReason, at: EpochMillis }),
);
const decodeKept = Schema.decodeUnknownOption(
  Schema.Struct({ coins: Schema.NullOr(Schema.Number), pieces: Schema.Number }),
);

const pairEndedReason = {
  "account-deleted": "partner-deleted-account",
  unpaired: "partner-unpaired",
} as const satisfies Record<typeof StoredNoticeReason.Type, PairEndedReason>;

// A storage error can quote a bound value, so nothing from it survives this label.
const guarded = <A>(run: () => Promise<A>) =>
  Effect.tryPromise({
    try: run,
    catch: (cause) => new AccountUnavailable({ reason: "directory-unavailable", cause }),
  });

/**
 * The erase is one D1 batch (a transaction), ordered by the foreign keys: non-cascading rows first.
 */
export const AccountRepositoryLive = (db: D1Database): Layer.Layer<AccountRepository> =>
  Layer.succeed(
    AccountRepository,
    AccountRepository.of(
      spanMethods("AccountRepository", {
        pairsOf: (userId) =>
          guarded(() =>
            db
              .prepare(
                `SELECT pair_id FROM pair_members WHERE user_id = ?1
               UNION
               SELECT pair_id FROM pair_history WHERE user_id = ?1`,
              )
              .bind(userId)
              .all<{ pair_id: string }>(),
          ).pipe(
            Effect.flatMap(({ results }) => decodePairIds(results.map(({ pair_id }) => pair_id))),
            Effect.mapError(
              (cause) => new AccountUnavailable({ reason: "directory-unavailable", cause }),
            ),
          ),

        erase: ({ userId, partner, at }) =>
          guarded(() =>
            db.batch([
              ...Option.match(partner, {
                onNone: () => [],
                onSome: (partnerId) => [
                  db
                    .prepare(
                      `INSERT INTO partner_notices (user_id, reason, at) VALUES (?, 'account-deleted', ?)
                     ON CONFLICT (user_id) DO UPDATE SET reason = excluded.reason, at = excluded.at`,
                    )
                    .bind(partnerId, at),
                ],
              }),
              db
                .prepare(
                  `DELETE FROM pair_members WHERE pair_id IN
                   (SELECT pair_id FROM pair_members WHERE user_id = ?)`,
                )
                .bind(userId),
              db.prepare("DELETE FROM invites WHERE owner_id = ?").bind(userId),
              db.prepare("DELETE FROM kept_wallets WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM kept_items WHERE user_id = ?").bind(userId),
              db
                .prepare("DELETE FROM blocks WHERE blocker_id = ?1 OR blocked_id = ?1")
                .bind(userId),
              db.prepare("DELETE FROM pair_history WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM pair_events WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM reported_events WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM onboarding_answers WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM quiz_answers WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM auth_user WHERE id = ?").bind(userId),
              db.prepare("DELETE FROM devices WHERE user_id = ?").bind(userId),
              db.prepare("DELETE FROM users WHERE id = ?").bind(userId),
            ]),
          ).pipe(Effect.asVoid),
      }),
    ),
  );

/** A notice counts only while its user has no pair. */
export const AccountNoticesLive = (db: D1Database): Layer.Layer<AccountNotices> =>
  Layer.succeed(
    AccountNotices,
    spanMethods("AccountNotices", {
      partnerLeft: (userId) =>
        Effect.tryPromise(() =>
          db
            .prepare(
              `SELECT reason, at FROM partner_notices
             WHERE user_id = ? AND NOT EXISTS (SELECT 1 FROM pair_members WHERE user_id = partner_notices.user_id)`,
            )
            .bind(userId)
            .first(),
        ).pipe(
          // An `unpaired` row doesn't decode here: app 1.0 reads this reason as a closed list.
          Effect.map((row) => (row === null ? Option.none() : decodeNotice(row))),
          Effect.catchCause(() =>
            Effect.logWarning("partner notice unreadable").pipe(Effect.as(Option.none())),
          ),
        ),
      pairEnded: (userId) =>
        Effect.tryPromise(() =>
          db
            .prepare(
              `SELECT reason, at FROM partner_notices
             WHERE user_id = ? AND NOT EXISTS (SELECT 1 FROM pair_members WHERE user_id = partner_notices.user_id)`,
            )
            .bind(userId)
            .first(),
        ).pipe(
          Effect.map((row) => (row === null ? Option.none() : decodeStoredNotice(row))),
          Effect.map(Option.map(({ reason, at }) => ({ reason: pairEndedReason[reason], at }))),
          Effect.catchCause(() =>
            Effect.logWarning("partner notice unreadable").pipe(Effect.as(Option.none())),
          ),
        ),
      kept: (userId) =>
        Effect.tryPromise(() =>
          db
            .prepare(
              `SELECT (SELECT coins FROM kept_wallets WHERE user_id = ?1) AS coins,
                      (SELECT count(*) FROM kept_items WHERE user_id = ?1) AS pieces
               WHERE NOT EXISTS (SELECT 1 FROM pair_members WHERE user_id = ?1)`,
            )
            .bind(userId)
            .first(),
        ).pipe(
          Effect.map((row) => (row === null ? Option.none() : decodeKept(row))),
          Effect.map(
            Option.flatMap(({ coins, pieces }) => {
              const share = { coins: Math.max(coins ?? 0, 0), pieces };
              return share.coins + share.pieces === 0 ? Option.none() : Option.some(share);
            }),
          ),
          Effect.catchCause(() =>
            Effect.logWarning("kept share unreadable").pipe(Effect.as(Option.none())),
          ),
        ),
    }),
  );
