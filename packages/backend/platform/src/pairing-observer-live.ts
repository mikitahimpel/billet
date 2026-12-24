import { Effect, Layer } from "effect";
import { freeInk, InkId } from "@billet/contracts-domain/inks";
import { PostageId } from "@billet/contracts-domain/postage";
import { RoomItemId, starterItems } from "@billet/contracts-domain/shop";
import { CoinEntryId } from "@billet/contracts-domain/coins";
import type { PairEndReason } from "@billet/contracts-domain/metrics";
import { Schema } from "effect";
import type { RoomJoin } from "@billet/backend-pair-room/room-command";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { DemoPartnerRepository } from "@billet/backend-demo-partner/demo-partner-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { type MetricEvent, Metrics } from "@billet/backend-metrics/metrics";
import { FeatureHooks } from "@billet/backend-modules/feature-hooks";
import { MediaStore } from "@billet/backend-notes/media-store";
import { PairRooms } from "@billet/backend-notes/pair-rooms";
import { mergeKept, splitKept } from "@billet/backend-pairing/kept-purchases";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PairingObserver } from "@billet/backend-pairing/pairing-observer";
import { ReviewRepository } from "@billet/backend-review/review-repository";
import { spanMethods } from "@billet/backend-observability/span-methods";

const decodeInk = Schema.decodeSync(InkId);
const decodeItem = Schema.decodeSync(RoomItemId);
const decodePostage = Schema.decodeUnknownSync(PostageId);
const decodeEntryId = Schema.decodeSync(CoinEntryId);

/**
 * A pair's room opens with who joined; when it ends, partners keep their purchase shares first.
 */
export const PairingObserverLive: Layer.Layer<
  PairingObserver,
  never,
  | FlagsService
  | Metrics
  | PairRooms
  | MediaStore
  | PairingRepository
  | DemoPartnerRepository
  | ReviewRepository
  | FeatureHooks
> = Layer.effect(
  PairingObserver,
  Effect.gen(function* () {
    const flags = yield* FlagsService;
    const metrics = yield* Metrics;
    const rooms = yield* PairRooms;
    const media = yield* MediaStore;
    const demos = yield* DemoPartnerRepository;
    const review = yield* ReviewRepository;
    const pairing = yield* PairingRepository;
    const hooks = yield* FeatureHooks;
    // A demo or App Review partner is a fixture: its invite isn't counted and its pair stays out of
    // the funnel. If the lookup fails, it counts as a person.
    const withBot = (users: ReadonlyArray<UserId>) =>
      Effect.forEach(users, (userId) =>
        Effect.zipWith(
          demos.isBot(userId),
          review.isPartner(userId),
          (bot, partner) => bot || partner,
        ),
      ).pipe(
        Effect.map((bots) => bots.includes(true)),
        Effect.catchCause(() => Effect.succeed(false)),
      );
    // The pair's first Inbox item: the room opens now, with who joined, instead of on first use.
    // If this fails, the first note or look at the cat opens it, without that item.
    // Welcome coins come once per account: a room opens without them when both members had a room
    // before. Unreadable history counts as none, so a failed lookup errs towards paying.
    const openRoom = Effect.fn("PairingObserver.openRoom")(function* (
      pairId: PairId,
      members: ReadonlyArray<UserId>,
      joined: RoomJoin,
    ) {
      const [first, second] = members;
      if (first === undefined || second === undefined) return;
      const earlier = yield* Effect.forEach(members, (userId) =>
        pairing.pairedBefore(userId, pairId).pipe(Effect.orElseSucceed(() => false)),
      );
      const welcomed = earlier.every(Boolean);
      yield* rooms.open(pairId, [first, second], joined, welcomed).pipe(Effect.ignore);
    });
    const isBot = (userId: UserId) =>
      demos.isBot(userId).pipe(Effect.catchCause(() => Effect.succeed(false)));

    // Purchases are never deleted: before the room goes, each partner keeps their share.
    const keepPurchases = Effect.fn("PairingObserver.keepPurchases")(function* (
      pairId: PairId,
      members: ReadonlyArray<UserId>,
    ) {
      const shop = yield* rooms.shop(pairId);
      if (shop === null) return;
      const people = yield* Effect.filter(members, (userId) =>
        Effect.map(isBot(userId), (b) => !b),
      );
      const kept = splitKept(people, {
        coins: shop.balance,
        inks: shop.inks.filter((ink) => ink !== freeInk),
        items: shop.items.filter((item) => !starterItems.includes(item)),
        postage: shop.postage ?? [],
      });
      yield* Effect.forEach(kept, ([userId, purchases]) => pairing.keep(userId, purchases), {
        discard: true,
      });
    });

    // The new pair's room is given what its members keep; the rows go once the room has it.
    const restorePurchases = Effect.fn("PairingObserver.restorePurchases")(function* (
      pairId: PairId,
      members: ReadonlyArray<UserId>,
    ) {
      const kept = yield* Effect.forEach(members, (userId) => pairing.kept(userId));
      const all = mergeKept(kept);
      if (all.inks.length > 0)
        yield* rooms.grantInks(
          pairId,
          all.inks.map((ink) => decodeInk(ink)),
        );
      if (all.items.length > 0)
        yield* rooms.grantItems(
          pairId,
          all.items.map((item) => decodeItem(item)),
        );
      if (all.postage.length > 0)
        yield* rooms.grantPostage(
          pairId,
          all.postage.map((id) => decodePostage(id)),
        );
      if (all.coins > 0) {
        yield* rooms.creditPurchase(pairId, {
          kind: "purchase",
          id: decodeEntryId(`purchase:kept-${pairId}`),
          ref: "kept",
          coins: all.coins,
        });
      }
      yield* Effect.forEach(members, (userId) => pairing.clearKept(userId), { discard: true });
    });

    /** `PairDissolved` for the one who ended it, `PartnerLeft` for the other; none for a bot. */
    const recordEnding = (
      pairId: PairId,
      members: ReadonlyArray<UserId>,
      by: UserId,
      reason: PairEndReason,
    ) =>
      withBot(members).pipe(
        Effect.flatMap((bot) =>
          bot
            ? Effect.void
            : metrics.recordMany(
                members.map((userId): MetricEvent => ({
                  userId,
                  pairId,
                  name: userId === by ? "PairDissolved" : "PartnerLeft",
                  detail: reason,
                })),
              ),
        ),
      );

    return PairingObserver.of(
      spanMethods("PairingObserver", {
        invited: (userId) =>
          withBot([userId]).pipe(
            Effect.flatMap((bot) =>
              bot ? Effect.void : metrics.record({ userId, name: "InviteCreated" }),
            ),
          ),
        paired: (pairId, members, { claimer, at }) =>
          Effect.all(
            [
              flags.assignPair(pairId).pipe(Effect.ignore),
              openRoom(pairId, members, { user: claimer, at }),
              restorePurchases(pairId, members).pipe(Effect.ignore),
              withBot(members).pipe(
                Effect.flatMap((bot) =>
                  Effect.forEach(
                    members,
                    (userId) =>
                      metrics.record({
                        userId,
                        pairId,
                        name: bot ? "DemoPairClaimed" : "PairClaimed",
                      }),
                    { discard: true },
                  ),
                ),
              ),
            ],
            { discard: true },
          ),
        unpaired: (pairId, members, { by, reason }) =>
          keepPurchases(pairId, members).pipe(
            Effect.andThen(Effect.all([rooms.destroy(pairId), media.removeAll(pairId)])),
            Effect.asVoid,
            Effect.orDie,
            Effect.andThen(hooks.pairEnded(pairId, members)),
            Effect.andThen(recordEnding(pairId, members, by, reason)),
          ),
      }),
    );
  }),
);
