import { Effect, Option } from "effect";
import type { TokenHash } from "@billet/backend-auth/auth-repository";
import type { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { AlreadyPaired, InvalidInvite } from "../src/pairing-error.ts";
import type {
  KeptPurchases,
  PairingRepository,
  PartnerReport,
  StoredInvite,
} from "../src/pairing-repository.ts";

export interface InMemoryPairingRepository {
  readonly repository: PairingRepository["Service"];
  /** Everything stored, as text, for assertions about what is and isn't kept. */
  readonly dump: Effect.Effect<string>;
  readonly noticeOf: (userId: UserId) => EpochMillis | undefined;
}

/** The test double for `PairingRepository`. Single-threaded, so each method is trivially atomic. */
export const makeInMemoryPairingRepository = (): InMemoryPairingRepository => {
  const invites = new Map<TokenHash, StoredInvite>();
  const pairs = new Map<UserId, PairId>();
  const formed = new Map<PairId, EpochMillis>();
  const blocks = new Map<string, EpochMillis>();
  const reports: PartnerReport[] = [];
  const keeping = new Map<UserId, KeptPurchases>();
  const notices = new Map<UserId, EpochMillis>();
  const history = new Map<UserId, Set<PairId>>();

  const removeInvites = (shouldRemove: (invite: StoredInvite) => boolean) => {
    for (const [hash, invite] of invites) {
      if (shouldRemove(invite)) invites.delete(hash);
    }
  };

  const repository: PairingRepository["Service"] = {
    saveInvite: (invite) =>
      Effect.suspend(() => {
        if (pairs.has(invite.ownerId)) return Effect.fail(new AlreadyPaired());
        removeInvites(
          ({ ownerId, expiresAt }) => ownerId === invite.ownerId || expiresAt <= invite.createdAt,
        );
        invites.set(invite.codeHash, invite);
        return Effect.void;
      }),
    claimInvite: ({ codeHash, claimerId, pairId, now }) =>
      Effect.suspend((): Effect.Effect<void, AlreadyPaired | InvalidInvite> => {
        if (pairs.has(claimerId)) return Effect.fail(new AlreadyPaired());
        const invite = invites.get(codeHash);
        if (invite === undefined) return Effect.fail(new InvalidInvite({ reason: "unknown" }));
        if (invite.ownerId === claimerId) {
          return Effect.fail(new InvalidInvite({ reason: "own-code" }));
        }
        if (invite.expiresAt <= now) return Effect.fail(new InvalidInvite({ reason: "expired" }));
        if (blocks.has(`${claimerId}>${invite.ownerId}`)) {
          return Effect.fail(new InvalidInvite({ reason: "blocked" }));
        }
        if (blocks.has(`${invite.ownerId}>${claimerId}`)) {
          return Effect.fail(new InvalidInvite({ reason: "unknown" }));
        }
        pairs.set(claimerId, pairId);
        pairs.set(invite.ownerId, pairId);
        formed.set(pairId, now);
        for (const member of [claimerId, invite.ownerId]) {
          history.set(member, new Set([...(history.get(member) ?? []), pairId]));
          notices.delete(member);
        }
        removeInvites(({ ownerId }) => ownerId === claimerId || ownerId === invite.ownerId);
        return Effect.void;
      }),
    findPair: (userId) => Effect.sync(() => Option.fromNullishOr(pairs.get(userId))),
    pairedAt: (pairId) =>
      Effect.sync(() =>
        [...pairs.values()].includes(pairId)
          ? Option.fromNullishOr(formed.get(pairId))
          : Option.none(),
      ),
    findMembers: (pairId) =>
      Effect.sync(() =>
        [...pairs].filter(([, memberPair]) => memberPair === pairId).map(([member]) => member),
      ),
    unpair: (userId) =>
      Effect.sync(() => {
        const pairId = pairs.get(userId);
        for (const [member, memberPair] of pairs) {
          if (memberPair === pairId) pairs.delete(member);
        }
      }),
    block: ({ blocker, blocked, at }) =>
      Effect.sync(() => {
        if (!blocks.has(`${blocker}>${blocked}`)) blocks.set(`${blocker}>${blocked}`, at);
        const pairId = pairs.get(blocker);
        for (const [member, memberPair] of pairs) {
          if (memberPair === pairId) pairs.delete(member);
        }
      }),
    keep: (userId, kept) =>
      Effect.sync(() => {
        const before = keeping.get(userId);
        keeping.set(userId, {
          coins: (before?.coins ?? 0) + kept.coins,
          inks: [...new Set([...(before?.inks ?? []), ...kept.inks])],
          items: [...new Set([...(before?.items ?? []), ...kept.items])],
          postage: [...new Set([...(before?.postage ?? []), ...kept.postage])],
        });
      }),
    kept: (userId) =>
      Effect.sync(() => keeping.get(userId) ?? { coins: 0, inks: [], items: [], postage: [] }),
    clearKept: (userId) => Effect.sync(() => void keeping.delete(userId)),
    noticePairEnded: (userId, at) => Effect.sync(() => void notices.set(userId, at)),
    pairedBefore: (userId, pairId) =>
      Effect.sync(
        () =>
          [...(history.get(userId) ?? [])].some((earlier) => earlier !== pairId) ||
          keeping.has(userId),
      ),
    blocked: (blocker) =>
      Effect.sync(() =>
        [...blocks]
          .filter(([key]) => key.startsWith(`${blocker}>`))
          .map(([key, at]) => ({ userId: key.slice(blocker.length + 1) as UserId, at }))
          .toSorted((a, b) => b.at - a.at),
      ),
    unblock: (blocker, blocked) => Effect.sync(() => void blocks.delete(`${blocker}>${blocked}`)),
    saveReport: (report) => Effect.sync(() => void reports.push(report)),
  };

  const dump = Effect.sync(() =>
    JSON.stringify({
      invites: [...invites],
      pairs: [...pairs],
      blocks: [...blocks],
      reports,
      keeping: [...keeping],
      notices: [...notices],
    }),
  );

  /** The notice `userId` would read while unpaired. */
  const noticeOf = (userId: UserId) => (pairs.has(userId) ? undefined : notices.get(userId));

  return { repository, dump, noticeOf };
};
