import { Effect, Layer } from "effect";
import { Digest, SecureRandom } from "effect/crypto";
import { DemoBots } from "@billet/backend-demo-partner/demo-bots";
import { Experiments } from "@billet/backend-flags/experiments";
import { FlagConfigRepository } from "@billet/backend-flags/flag-config-repository";
import { FlagsRepository } from "@billet/backend-flags/flags-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { makeInMemoryFlagConfigRepository } from "@billet/backend-flags/test/in-memory-flag-config-repository";
import { makeInMemoryFlagsRepository } from "@billet/backend-flags/test/in-memory-flags-repository";
import { FlowEditor } from "@billet/backend-flows/flow-editor";
import { FlowRunStore } from "@billet/backend-flows/flow-run-store";
import { FlowStore } from "@billet/backend-flows/flow-store";
import { makeInMemoryFlowRunStore } from "@billet/backend-flows/test/in-memory-flow-run-store";
import { makeInMemoryFlowStore } from "@billet/backend-flows/test/in-memory-flow-store";
import { OnboardingCatalogue } from "@billet/backend-onboarding/catalogue";
import { PairMoods } from "@billet/backend-pairing/pair-moods";
import { PairProfileRepository } from "@billet/backend-pairing/pair-profile-repository";
import { PairingObserver } from "@billet/backend-pairing/pairing-observer";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PairingService } from "@billet/backend-pairing/pairing-service";
import { makeInMemoryPairingRepository } from "@billet/backend-pairing/test/in-memory-pairing-repository";
import { ReviewRepository } from "@billet/backend-review/review-repository";
import { ReviewService } from "@billet/backend-review/review-service";
import { makeInMemoryReviewRepository } from "@billet/backend-review/test/in-memory-review-repository";
import { InMemoryShopArt } from "@billet/backend-shop/test/in-memory-shop-art";
import { InMemoryShopStore } from "@billet/backend-shop/test/in-memory-shop-store";
import { AdminData } from "../src/admin-data.ts";
import { CurrentAdmin, PanelEnvironment } from "../src/admin-panel-api-live.ts";
import { AnalyticsEngineReader } from "../src/analytics-engine-reader.ts";
import { AppStatusStore } from "../src/app-status-store.ts";
import { FunnelStore } from "../src/funnel-store.ts";
import { makeInMemoryAppStatusStore } from "./in-memory-app-status-store.ts";
import { makeInMemoryFunnelStore } from "./in-memory-funnel-store.ts";

const crypto = Layer.mergeAll(Digest.layerWebCrypto, SecureRandom.layerWebCrypto);

export const inMemoryFlowEditor = () =>
  FlowEditor.layer.pipe(
    Layer.provide(
      Layer.mergeAll(
        Layer.succeed(FlowStore, makeInMemoryFlowStore()),
        Layer.succeed(FlowRunStore, makeInMemoryFlowRunStore()),
      ),
    ),
  );

export const inMemoryReview = () => {
  const pairing = PairingService.layer.pipe(
    Layer.provide(
      Layer.mergeAll(
        Layer.succeed(PairingRepository, makeInMemoryPairingRepository().repository),
        PairingObserver.silent,
        PairMoods.none,
        PairProfileRepository.none,
        crypto,
      ),
    ),
  );
  return ReviewService.layer.pipe(
    Layer.provide(
      Layer.mergeAll(
        pairing,
        Layer.succeed(DemoBots, { start: () => Effect.void, stop: () => Effect.void }),
        Layer.succeed(ReviewRepository, makeInMemoryReviewRepository().repository),
        crypto,
      ),
    ),
  );
};

const emptyAdminData = Layer.succeed(AdminData, {
  events: Effect.succeed([]),
  details: Effect.succeed([]),
  installs: Effect.succeed([]),
  assignments: Effect.succeed([]),
  userCount: Effect.succeed(0),
  purchases: () => Effect.succeed({ purchases: [], ledger: [], notifications: [] }),
  economy: () => Effect.succeed({ days: [], pairDays: [] }),
  onboarding: Effect.succeed({ rows: [], accounts: 0 }),
  reports: () => Effect.succeed({ reports: [], total: 0 }),
  pair: () => Effect.succeed({ members: 0, pairedAt: null }),
});

/**
 * Every service the panel's routes need, empty and in memory, signed in as `email`. A test
 * provides its own first; these fill the rest.
 */
export const quietPanelServices = (email = "owner@example.com") =>
  Layer.mergeAll(
    FlagsService.layer,
    inMemoryFlowEditor(),
    inMemoryReview(),
    Layer.succeed(CurrentAdmin, { email }),
    Layer.succeed(PanelEnvironment, { name: "dev" }),
  ).pipe(
    Layer.provideMerge(
      Layer.mergeAll(
        emptyAdminData,
        Layer.succeed(FlagsRepository, makeInMemoryFlagsRepository().repository),
        Layer.succeed(FlagConfigRepository, makeInMemoryFlagConfigRepository().repository),
        Layer.succeed(PairingRepository, makeInMemoryPairingRepository().repository),
        Experiments.with([]),
        Layer.succeed(FunnelStore, makeInMemoryFunnelStore().store),
        Layer.succeed(AppStatusStore, makeInMemoryAppStatusStore().store),
        InMemoryShopStore(),
        InMemoryShopArt(),
        AnalyticsEngineReader.none,
        OnboardingCatalogue.seed,
        crypto,
      ),
    ),
  );
