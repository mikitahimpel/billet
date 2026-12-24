import { Clock, Context, Duration, Effect, Layer, Option, Schema } from "effect";
import { Digest, SecureRandom } from "effect/crypto";
import {
  InviteCode,
  inviteCodeAlphabet,
  inviteCodeLength,
  type UserId,
} from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import type { CreateInviteResponse } from "@billet/contracts-http-api/invite";
import type {
  DisplayName,
  PairResponse,
  SetTogetherSinceRequest,
} from "@billet/contracts-http-api/pair";
import type { BlockedResponse, ReportPartnerRequest } from "@billet/contracts-http-api/safety";
import {
  type AlreadyPaired,
  type InvalidInvite,
  NotPaired,
  type PairingUnavailable,
} from "./pairing-error.ts";
import { PairMoods } from "./pair-moods.ts";
import { PairProfileRepository } from "./pair-profile-repository.ts";
import { PairingObserver } from "./pairing-observer.ts";
import { PairingRepository } from "./pairing-repository.ts";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";

/** Long enough to reach someone asleep, short enough that a leaked code goes stale. */
export const inviteLifetime = Duration.hours(24);

const decodeInviteCode = Schema.decodeSync(InviteCode);
const decodePairId = Schema.decodeSync(PairId);

const encoder = new TextEncoder();

/** Routes never see the repository. */
export class PairingService extends Context.Service<
  PairingService,
  {
    /** Replaces the caller's earlier code. */
    readonly createInvite: (
      userId: UserId,
    ) => Effect.Effect<CreateInviteResponse, AlreadyPaired | PairingUnavailable>;
    readonly claimInvite: (
      userId: UserId,
      code: InviteCode,
    ) => Effect.Effect<PairId, InvalidInvite | AlreadyPaired | PairingUnavailable>;
    /** The partner is told, through their account, until they pair again. */
    readonly unpair: (userId: UserId) => Effect.Effect<void, PairingUnavailable>;
    /** Until the blocker unblocks: the two can't pair. The partner is told as for an unpair. */
    readonly blockPartner: (userId: UserId) => Effect.Effect<void, NotPaired | PairingUnavailable>;
    readonly blocked: (userId: UserId) => Effect.Effect<BlockedResponse, PairingUnavailable>;
    readonly unblock: (userId: UserId, blocked: UserId) => Effect.Effect<void, PairingUnavailable>;
    /** The pair stays. */
    readonly reportPartner: (
      userId: UserId,
      request: ReportPartnerRequest,
    ) => Effect.Effect<void, NotPaired | PairingUnavailable>;
    readonly setDisplayName: (
      userId: UserId,
      name: DisplayName | null,
    ) => Effect.Effect<void, PairingUnavailable>;
    readonly setTogetherSince: (
      userId: UserId,
      request: SetTogetherSinceRequest,
    ) => Effect.Effect<void, NotPaired | PairingUnavailable>;
    /** The caller first. */
    readonly pair: (userId: UserId) => Effect.Effect<PairResponse, NotPaired | PairingUnavailable>;
  }
>()("@billet/backend-pairing/PairingService") {
  static readonly layer: Layer.Layer<
    PairingService,
    never,
    | PairingRepository
    | PairProfileRepository
    | PairingObserver
    | PairMoods
    | Digest.Digest
    | SecureRandom.SecureRandom
  > = Layer.effect(
    PairingService,
    Effect.gen(function* () {
      const repository = yield* PairingRepository;
      const observer = yield* PairingObserver;
      const moods = yield* PairMoods;
      const profiles = yield* PairProfileRepository;
      const digest = yield* Digest.Digest;
      const random = yield* SecureRandom.SecureRandom;

      // Side effects of a committed pairing: a failure is logged and never undoes or fails it.
      const afterwards = (effect: Effect.Effect<void>) =>
        effect.pipe(Effect.catchCause(() => Effect.logWarning("pairing follow-up failed")));

      const hash = (code: InviteCode) => digest.digestHex(Digest.sha256, encoder.encode(code));

      // The alphabet has 32 symbols, so masking a random byte to 5 bits picks one without bias.
      const newCode = Effect.map(random.randomBytes(inviteCodeLength), (bytes) =>
        decodeInviteCode(Array.from(bytes, (byte) => inviteCodeAlphabet[byte & 31]).join("")),
      );

      const createInvite = Effect.fn("PairingService.createInvite")(function* (
        ownerId: UserId,
      ): Effect.fn.Return<CreateInviteResponse, AlreadyPaired | PairingUnavailable> {
        yield* annotateRefs({ user: ownerId });
        const code = yield* newCode;
        const createdAt = yield* Clock.currentTimeMillis;
        const expiresAt = createdAt + Duration.toMillis(inviteLifetime);
        yield* repository.saveInvite({
          codeHash: yield* hash(code),
          ownerId,
          createdAt,
          expiresAt,
        });
        yield* afterwards(observer.invited(ownerId));
        return { code, expiresAt };
      });

      const claimInvite = Effect.fn("PairingService.claimInvite")(function* (
        claimerId: UserId,
        code: InviteCode,
      ): Effect.fn.Return<PairId, InvalidInvite | AlreadyPaired | PairingUnavailable> {
        const pairId = decodePairId(yield* random.uuidV4());
        yield* annotateRefs({ user: claimerId, pair: pairId });
        const now = yield* Clock.currentTimeMillis;
        yield* repository.claimInvite({ codeHash: yield* hash(code), claimerId, pairId, now });
        yield* afterwards(
          repository.findMembers(pairId).pipe(
            Effect.orDie,
            Effect.flatMap((members) =>
              observer.paired(pairId, members, { claimer: claimerId, at: now }),
            ),
          ),
        );
        return pairId;
      });

      const pair = Effect.fn("PairingService.pair")(function* (
        userId: UserId,
      ): Effect.fn.Return<PairResponse, NotPaired | PairingUnavailable> {
        const found = yield* repository.findPair(userId);
        if (Option.isNone(found)) return yield* Effect.fail(new NotPaired());
        const pairId = found.value;
        const partner = (yield* repository.findMembers(pairId)).find((member) => member !== userId);
        // The pair ended between the two reads.
        if (partner === undefined) return yield* Effect.fail(new NotPaired());
        const names = yield* profiles.names([userId, partner]);
        const togetherSince = yield* profiles.togetherSince(pairId);
        const pairedAt = yield* repository.pairedAt(pairId);
        const partnerHasDrawingWidget = yield* profiles.hasDrawingWidget(partner);
        return {
          pairId,
          members: [userId, partner],
          moods: yield* moods.latest(pairId),
          names,
          ...(Option.isSome(togetherSince) ? { togetherSince: togetherSince.value } : {}),
          ...(Option.isSome(pairedAt) ? { pairedAt: pairedAt.value } : {}),
          partnerHasDrawingWidget,
        };
      });

      const setDisplayName = Effect.fn("PairingService.setDisplayName")(function* (
        userId: UserId,
        name: DisplayName | null,
      ): Effect.fn.Return<void, PairingUnavailable> {
        yield* annotateRefs({ user: userId });
        yield* profiles.setName(userId, name);
      });

      const setTogetherSince = Effect.fn("PairingService.setTogetherSince")(function* (
        userId: UserId,
        request: SetTogetherSinceRequest,
      ): Effect.fn.Return<void, NotPaired | PairingUnavailable> {
        const found = yield* repository.findPair(userId);
        if (Option.isNone(found)) return yield* Effect.fail(new NotPaired());
        yield* annotateRefs({ user: userId, pair: found.value });
        yield* profiles.setTogetherSince(found.value, request.day, request.ifUnset === true);
      });

      const unpair = Effect.fn("PairingService.unpair")(function* (
        userId: UserId,
      ): Effect.fn.Return<void, PairingUnavailable> {
        const pair = yield* repository.findPair(userId);
        const members = Option.isSome(pair) ? yield* repository.findMembers(pair.value) : [];
        yield* repository.unpair(userId);
        if (Option.isSome(pair)) {
          yield* afterwards(tellPartners(members, userId));
          yield* afterwards(
            observer.unpaired(pair.value, members, { by: userId, reason: "unpaired" }),
          );
        }
      });

      // The ones left behind learn of it on their next account read; the one who ended it knows.
      const tellPartners = (members: ReadonlyArray<UserId>, by: UserId) =>
        Effect.gen(function* () {
          const at = yield* Clock.currentTimeMillis;
          const others = members.filter((member) => member !== by);
          yield* Effect.forEach(others, (other) => repository.noticePairEnded(other, at), {
            discard: true,
          });
        }).pipe(Effect.orDie);

      const partnerOf = Effect.fn("PairingService.partnerOf")(function* (
        userId: UserId,
      ): Effect.fn.Return<{ pairId: PairId; partner: UserId }, NotPaired | PairingUnavailable> {
        const found = yield* repository.findPair(userId);
        if (Option.isNone(found)) return yield* Effect.fail(new NotPaired());
        const partner = (yield* repository.findMembers(found.value)).find(
          (member) => member !== userId,
        );
        if (partner === undefined) return yield* Effect.fail(new NotPaired());
        return { pairId: found.value, partner };
      });

      const blockPartner = Effect.fn("PairingService.blockPartner")(function* (
        userId: UserId,
      ): Effect.fn.Return<void, NotPaired | PairingUnavailable> {
        const { pairId, partner } = yield* partnerOf(userId);
        yield* repository.block({
          blocker: userId,
          blocked: partner,
          at: yield* Clock.currentTimeMillis,
        });
        yield* afterwards(tellPartners([userId, partner], userId));
        yield* afterwards(
          observer.unpaired(pairId, [userId, partner], { by: userId, reason: "blocked" }),
        );
      });

      const blocked = Effect.fn("PairingService.blocked")(function* (
        userId: UserId,
      ): Effect.fn.Return<BlockedResponse, PairingUnavailable> {
        const people = yield* repository.blocked(userId);
        const names = yield* profiles.names(people.map((person) => person.userId));
        return {
          blocked: people.map(({ userId: blockedId, at }) => {
            const name = names.find((one) => one.userId === blockedId);
            return name === undefined
              ? { userId: blockedId, at }
              : { userId: blockedId, displayName: name.displayName, at };
          }),
        };
      });

      const unblock = Effect.fn("PairingService.unblock")(function* (
        userId: UserId,
        blockedId: UserId,
      ): Effect.fn.Return<void, PairingUnavailable> {
        yield* annotateRefs({ user: userId });
        yield* repository.unblock(userId, blockedId);
      });

      const reportPartner = Effect.fn("PairingService.reportPartner")(function* (
        userId: UserId,
        request: ReportPartnerRequest,
      ): Effect.fn.Return<void, NotPaired | PairingUnavailable> {
        const { pairId, partner } = yield* partnerOf(userId);
        yield* repository.saveReport({
          id: yield* random.uuidV4(),
          reporter: userId,
          reported: partner,
          pairId,
          reason: request.reason,
          details: request.details,
          noteId: request.noteId,
          at: yield* Clock.currentTimeMillis,
        });
        // The alert on reports matches this fixed message; the admin's Reports tab has the rest.
        yield* Effect.logWarning("partner report received").pipe(
          Effect.annotateLogs({ reason: request.reason, onNote: request.noteId !== undefined }),
        );
      });

      return PairingService.of({
        createInvite,
        claimInvite,
        unpair,
        blockPartner,
        blocked,
        unblock,
        reportPartner,
        setDisplayName,
        setTogetherSince,
        pair,
      });
    }),
  );
}
