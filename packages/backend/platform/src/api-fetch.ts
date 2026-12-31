import { type Context, Layer } from "effect";
import { Digest, Mac, SecureRandom, Signature } from "effect/crypto";
import { HttpRouter } from "effect/http";
import { socketRoute } from "@billet/contracts-realtime/socket-route";
import { AccountDeletion } from "@billet/backend-account/account-deletion";
import { AccountRoutes } from "@billet/backend-account/account-routes";
import { AuthRoutes } from "@billet/backend-auth/auth-routes";
import { AuthService } from "@billet/backend-auth/auth-service";
import { DemoPartnerRoutes } from "@billet/backend-demo-partner/demo-partner-routes";
import { DemoPartnerService } from "@billet/backend-demo-partner/demo-partner-service";
import { DatesRoutes } from "@billet/backend-dates/dates-routes";
import { GuessCatalogRoutes } from "@billet/backend-guess/guess-catalog-routes";
import { Experiments, type Experiment } from "@billet/backend-flags/experiments";
import { FlagsRoutes } from "@billet/backend-flags/flags-routes";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { NoCheckout } from "@billet/backend-flows/checkout-provider";
import { FlowsConfig } from "@billet/backend-flows/flows-config";
import { flowPreflight, FlowsRoutes } from "@billet/backend-flows/flows-routes";
import { FlowsService } from "@billet/backend-flows/flows-service";
import { MockCheckout } from "@billet/backend-flows/mock-checkout";
import { ServiceStatus } from "@billet/backend-flags/service-status";
import type { AppStatus } from "@billet/contracts-http-api/status";
import { MetricsRoutes } from "@billet/backend-metrics/metrics-routes";
import { ActivityRoutes } from "@billet/backend-notes/activity-routes";
import { ActivityService } from "@billet/backend-notes/activity-service";
import { CatRoutes } from "@billet/backend-notes/cat-routes";
import { MoodRoutes } from "@billet/backend-notes/mood-routes";
import { MoodService } from "@billet/backend-notes/mood-service";
import { StreakRoutes } from "@billet/backend-notes/streak-routes";
import { StreakService } from "@billet/backend-notes/streak-service";
import { GiftsRoutes } from "@billet/backend-notes/gifts-routes";
import { GiftsService } from "@billet/backend-notes/gifts-service";
import { ListsRoutes } from "@billet/backend-notes/lists-routes";
import { ListsService } from "@billet/backend-notes/lists-service";
import { PickTonightRoutes } from "@billet/backend-notes/pick-tonight-routes";
import { PickTonightService } from "@billet/backend-notes/pick-tonight-service";
import { GuessRoutes } from "@billet/backend-notes/guess-routes";
import { GuessService } from "@billet/backend-notes/guess-service";
import { RiddleRoutes } from "@billet/backend-notes/riddle-routes";
import { RiddleService } from "@billet/backend-notes/riddle-service";
import { SchoolRoutes } from "@billet/backend-notes/school-routes";
import { SchoolService } from "@billet/backend-notes/school-service";
import { StoryRoutes } from "@billet/backend-notes/story-routes";
import { StoryService } from "@billet/backend-notes/story-service";
import { PairGamesRoutes } from "@billet/backend-notes/pair-games-routes";
import { PairGamesService } from "@billet/backend-notes/pair-games-service";
import { PlayRoutes } from "@billet/backend-notes/play-routes";
import { PlayService } from "@billet/backend-notes/play-service";
import { ReactionRoutes } from "@billet/backend-notes/reaction-routes";
import { ReactionService } from "@billet/backend-notes/reaction-service";
import { CatService } from "@billet/backend-notes/cat-service";
import { NotesRoutes } from "@billet/backend-notes/notes-routes";
import { OnboardingCatalogue } from "@billet/backend-onboarding/catalogue";
import { OnboardingRoutes } from "@billet/backend-onboarding/onboarding-routes";
import { OnboardingService } from "@billet/backend-onboarding/onboarding-service";
import { NotesService } from "@billet/backend-notes/notes-service";
import { PairingRoutes } from "@billet/backend-pairing/pairing-routes";
import { PairingService } from "@billet/backend-pairing/pairing-service";
import { PaymentsConfig, settingsForStage } from "@billet/backend-payments/payments-config";
import { PaymentsRoutes } from "@billet/backend-payments/payments-routes";
import { PlusRoutes } from "@billet/backend-payments/plus-routes";
import { QuizRoutes } from "@billet/backend-quiz/quiz-routes";
import { QuizService } from "@billet/backend-quiz/quiz-service";
import { RecapRoutes } from "@billet/backend-recap/recap-routes";
import { RecapService } from "@billet/backend-recap/recap-service";
import { PlusService } from "@billet/backend-payments/plus-service";
import { PaymentsService } from "@billet/backend-payments/payments-service";
import { ReviewRoutes } from "@billet/backend-review/review-routes";
import { ReviewService } from "@billet/backend-review/review-service";
import { TitleCache } from "@billet/backend-titles/title-cache";
import { TitleCatalog } from "@billet/backend-titles/title-catalog";
import { TitlesRoutes } from "@billet/backend-titles/titles-routes";
import { WikidataCatalog } from "@billet/backend-titles/wikidata-catalog";
import { isAdminPath, respondAdmin } from "./admin-fetch.ts";
import { respondAppLink } from "./app-links.ts";
import { countInvitePage, opensInvitePage } from "./invite-page-count.ts";
import { readServedStatus } from "./app-status-live.ts";
import { gateRequest } from "./maintenance-gate.ts";
import { FlagConfigRepositoryLive } from "./flag-config-repository-live.ts";
import { FlagsRepositoryLive } from "./flags-repository-live.ts";
import { FlowRunStoreLive } from "./flow-run-store-live.ts";
import { FlowStoreLive } from "./flow-store-live.ts";
import { ClaimSwitchLive, FlowsSwitchLive } from "./flows-switch-live.ts";
import { RunEventGateLive } from "./run-event-gate-live.ts";
import { WebPlusLive } from "./web-plus-live.ts";
import { OnboardingRepositoryLive } from "./onboarding-repository-live.ts";
import { AccountNoticesLive, AccountRepositoryLive } from "./account-repository-live.ts";
import { AppleIdentityLive } from "./apple-identity-live.ts";
import { AppleTokenRevokerLive, signInWithAppleKeyOf } from "./apple-token-revoker-live.ts";
import { AuthRepositoryLive } from "./auth-repository-live.ts";
import { DemoBotsLive } from "./demo-bots-live.ts";
import { DemoPartnerRepositoryLive } from "./demo-partner-repository-live.ts";
import { BetterAuthEngineLive } from "./better-auth-engine.ts";
import { MediaStoreLive } from "./media-store-live.ts";
import { ShopArtLive } from "./shop-art-live.ts";
import { ShopStoreLive } from "./shop-store-live.ts";
import { ShopCatalogRoutes } from "@billet/backend-shop/shop-routes";
import { MetricsLive } from "./metrics-live.ts";
import { WebEventStoreLive } from "./web-event-store-live.ts";
import { PairMoodsLive } from "./pair-moods-live.ts";
import { PairProfileRepositoryLive } from "./pair-profile-repository-live.ts";
import { PairingObserverLive } from "./pairing-observer-live.ts";
import { PairRoomsLive } from "./pair-rooms-live.ts";
import { PairingRepositoryLive } from "./pairing-repository-live.ts";
import { ReviewRepositoryLive } from "./review-repository-live.ts";
import { PaymentsRepositoryLive } from "./payments-repository-live.ts";
import { PaymentsSwitchLive } from "./payments-switch-live.ts";
import { PlusGateLive } from "./plus-gate-live.ts";
import { QuizAccessLive } from "./quiz-access-live.ts";
import { PlayAccessLive } from "./play-access-live.ts";
import { RecapAccessLive } from "./recap-access-live.ts";
import { allExperiments, FeatureHooksLive, moduleRoutes } from "./feature-modules.ts";
import { PartnerPushLive } from "./partner-push-live.ts";
import { QuizRepositoryLive } from "./quiz-repository-live.ts";
import { PlusRepositoryLive } from "./plus-repository-live.ts";
import { PairWalletLive } from "./pair-wallet-live.ts";
import { respondPlaceholder } from "./placeholder-fetch.ts";
import { withRequestSpan } from "./observability.ts";
import { limitRequest } from "./rate-limit.ts";
import { respondSocket } from "./socket-fetch.ts";
import { TitleCacheLive } from "./title-cache-live.ts";
import { TitleSourceChoiceLive } from "./title-source-choice-live.ts";
import { tmdbFor } from "./tmdb-live.ts";
import { WikidataLive } from "./wikidata-live.ts";
import type { WorkerEnv } from "./worker-env.ts";
import { type Now, systemNow } from "./wall-clock.ts";

/** Where checkouts lead back to when the stage names no other site. */
const defaultSiteOrigin = "https://ourio.app";

const apiRoutes = (
  env: WorkerEnv,
  experiments: ReadonlyArray<Experiment>,
  status: AppStatus,
  apiOrigin: string,
) => {
  // The stage decides which App Store environments count, and whether the dev extras exist at all.
  const settings = settingsForStage(env.STAGE);
  const payments = PaymentsConfig.with(settings);
  const plusServices = PaymentsService.layer.pipe(
    Layer.provideMerge(PlusService.layer),
    Layer.provide(PairWalletLive.pipe(Layer.provide(NotesService.layer))),
  );
  const checkout = settings.devTools
    ? MockCheckout(apiOrigin).pipe(
        Layer.provide(Mac.layerWebCrypto.pipe(Layer.provide(SecureRandom.layerWebCrypto))),
      )
    : NoCheckout;
  const titleCache = env.TITLES === undefined ? TitleCache.memory() : TitleCacheLive(env.TITLES);
  const pairing = PairingService.layer.pipe(
    Layer.provide(PairingObserverLive.pipe(Layer.provide(FlagsService.layer))),
    Layer.provide(PairMoodsLive.pipe(Layer.provide(MoodService.layer))),
    Layer.provide(PairProfileRepositoryLive(env.DB)),
  );
  // The chest's Plus games are open to everyone until `play-place` is on for the pair, except on
  // dev; then a new game past the free one needs the pair's Plus.
  const playAccess = PlayAccessLive.pipe(
    Layer.provide(
      Layer.mergeAll(
        FlagsService.layer,
        PlusGateLive.pipe(Layer.provide(FlagsService.layer)),
        plusServices,
      ),
    ),
  );
  return Layer.mergeAll(
    AuthRoutes,
    settings.devTools ? DemoPartnerRoutes : Layer.empty,
    AccountRoutes,
    PairingRoutes,
    ReviewRoutes,
    NotesRoutes,
    ActivityRoutes,
    CatRoutes,
    ReactionRoutes,
    MoodRoutes,
    StreakRoutes,
    GiftsRoutes,
    ListsRoutes,
    PickTonightRoutes,
    StoryRoutes,
    PairGamesRoutes,
    PlayRoutes,
    SchoolRoutes,
    GuessRoutes,
    RiddleRoutes,
    TitlesRoutes,
    FlagsRoutes,
    DatesRoutes,
    ShopCatalogRoutes,
    GuessCatalogRoutes,
    MetricsRoutes,
    PaymentsRoutes,
    PlusRoutes,
    OnboardingRoutes,
    FlowsRoutes,
    QuizRoutes,
    RecapRoutes,
    moduleRoutes(env),
  ).pipe(
    Layer.provide(
      Layer.mergeAll(
        AuthService.layer,
        AccountDeletion.layer,
        pairing,
        DemoPartnerService.layer.pipe(
          Layer.provide(
            Layer.mergeAll(pairing, AccountDeletion.layer, DemoBotsLive(env.PAIR_ROOM)),
          ),
        ),
        // Its partner's bot is keyed on the one review user.
        ReviewService.layer.pipe(
          Layer.provide(Layer.mergeAll(pairing, DemoBotsLive(env.PAIR_ROOM))),
        ),
        NotesService.layer,
        ActivityService.layer,
        CatService.layer.pipe(Layer.provide(playAccess)),
        ReactionService.layer,
        MoodService.layer,
        StreakService.layer,
        GiftsService.layer,
        ListsService.layer,
        PickTonightService.layer,
        StoryService.layer.pipe(Layer.provide(playAccess)),
        PairGamesService.layer.pipe(Layer.provide(playAccess)),
        PlayService.layer.pipe(Layer.provide(playAccess)),
        SchoolService.layer,
        GuessService.layer,
        RiddleService.layer,
        TitleCatalog.layer.pipe(
          Layer.provide(Layer.mergeAll(tmdbFor(env.TMDB_TOKEN, env.STAGE), titleCache)),
        ),
        WikidataCatalog.layer.pipe(Layer.provide(Layer.mergeAll(WikidataLive(), titleCache))),
        // TMDB or Wikidata per pair, by `titles-free`; dev always gets Wikidata.
        TitleSourceChoiceLive.pipe(Layer.provide(FlagsService.layer)),
        FlagsService.layer,
        ServiceStatus.with(status),
        plusServices,
        // Web flows answer 404 until the `web-flows` flag is on for everyone; only dev sells,
        // through the mock checkout.
        FlowsService.layer.pipe(Layer.provide(WebPlusLive.pipe(Layer.provide(plusServices)))),
        FlowsSwitchLive.pipe(Layer.provide(FlagsService.layer)),
        // The app offers a claim code only while `web-claim` is on for everyone too.
        ClaimSwitchLive.pipe(Layer.provide(FlagsService.layer)),
        // The same layer as below, so the mock's page and its webhook share one signing key.
        checkout,
        // Plus is off until the `plus` flag says `on`, except on dev; never for a declared minor.
        PlusGateLive.pipe(Layer.provide(FlagsService.layer)),
        // Buying coins is off until the `payments` flag says `on` for the pair, except on dev.
        PaymentsSwitchLive.pipe(Layer.provide(FlagsService.layer)),
        payments,
        OnboardingService.layer,
        // The quiz answers 404 until `pair-report` is on for the pair, except on dev; its
        // reading needs the pair's Plus.
        QuizService.layer.pipe(
          Layer.provide(
            QuizAccessLive.pipe(
              Layer.provide(
                Layer.mergeAll(
                  FlagsService.layer,
                  PlusGateLive.pipe(Layer.provide(FlagsService.layer)),
                  plusServices,
                ),
              ),
            ),
          ),
        ),
        // The weekly recap answers 404 until `weekly-recap` is on for the pair, except on dev;
        // its insights need the pair's Plus.
        RecapService.layer.pipe(
          Layer.provide(
            RecapAccessLive(env.PAIR_ROOM).pipe(
              Layer.provide(
                Layer.mergeAll(
                  FlagsService.layer,
                  PlusGateLive.pipe(Layer.provide(FlagsService.layer)),
                  plusServices,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    Layer.provide(
      Layer.mergeAll(
        AuthRepositoryLive(env.DB),
        BetterAuthEngineLive(env.DB),
        AccountRepositoryLive(env.DB),
        AccountNoticesLive(env.DB),
        DemoPartnerRepositoryLive(env.DB),
        ReviewRepositoryLive(env.DB),
        AppleTokenRevokerLive(signInWithAppleKeyOf(env)),
        PairingRepositoryLive(env.DB),
        PaymentsRepositoryLive(env.DB),
        PlusRepositoryLive(env.DB),
        QuizRepositoryLive(env.DB),
        FeatureHooksLive(env),
        PartnerPushLive(env),
        payments,
        FlagsRepositoryLive(env.DB),
        FlagConfigRepositoryLive(env.DB, caches.default),
        OnboardingRepositoryLive(env.DB),
        OnboardingCatalogue.seed,
        MetricsLive(env),
        WebEventStoreLive(env.WEB_EVENT_STREAM),
        Experiments.with(experiments),
        MediaStoreLive(env.MEDIA),
        ShopStoreLive(env.DB),
        ShopArtLive(env.MEDIA),
        FlowStoreLive(env.DB),
        FlowRunStoreLive(env.DB),
        RunEventGateLive(caches.default),
        Layer.succeed(FlowsConfig, { siteOrigin: env.FLOWS_SITE_ORIGIN ?? defaultSiteOrigin }),
        checkout,
        PairRoomsLive(env.PAIR_ROOM),
        AppleIdentityLive,
        Digest.layerWebCrypto,
        SecureRandom.layerWebCrypto,
        Signature.layerWebCrypto.pipe(Layer.provide(SecureRandom.layerWebCrypto)),
      ),
    ),
  );
};

// Per request: its services hold I/O a Worker can't share.
// The deploy smoke test reads the placeholder.
export const respondApi = (
  request: Request,
  env: WorkerEnv,
  ctx: ExecutionContext,
  experiments: ReadonlyArray<Experiment> = allExperiments,
  now: Now = systemNow,
): Promise<Response> => {
  const { pathname } = new URL(request.url);
  const preflight = flowPreflight(request);
  if (preflight !== undefined) return Promise.resolve(preflight);
  if (pathname.startsWith("/v1/")) {
    return withRequestSpan(request, env, (context) =>
      routeApi(request, env, ctx, experiments, context, now),
    );
  }
  if (isAdminPath(pathname)) {
    return withRequestSpan(request, env, (context) =>
      respondAdmin(request, env, ctx, { experiments, context }),
    );
  }
  const appLink = respondAppLink(pathname);
  if (appLink === undefined) return Promise.resolve(respondPlaceholder(env.STACK));
  return limitRequest(request, env.DB, now()).then((limited) => {
    if (limited === undefined && opensInvitePage(request)) ctx.waitUntil(countInvitePage(env));
    return limited === undefined
      ? appLink
      : new Response("Too many tries. Open the link again in a minute.", {
          status: 429,
          headers: {
            "content-type": "text/plain; charset=utf-8",
            "cache-control": "no-store",
            "retry-after": limited.headers.get("retry-after") ?? "60",
          },
        });
  });
};

const routeApi = async (
  request: Request,
  env: WorkerEnv,
  ctx: ExecutionContext,
  experiments: ReadonlyArray<Experiment>,
  context: Context.Context<never>,
  now: Now,
): Promise<Response> => {
  // `/v1/status` and the maintenance 503 must answer while D1 is down, so nothing before this may
  // touch the database.
  const status = await readServedStatus(env.STATUS);
  const gated = gateRequest(request, status, now());
  if (gated !== undefined) return gated;

  if (new URL(request.url).pathname === socketRoute.path)
    return respondSocket(request, env, context);

  const limited = await limitRequest(request, env.DB, now());
  if (limited !== undefined) return limited;

  const apiOrigin = new URL(request.url).origin;
  const { handler, dispose } = HttpRouter.toWebHandler(
    apiRoutes(env, experiments, status, apiOrigin),
    {
      disableLogger: true,
    },
  );
  try {
    return await handler(request, context);
  } finally {
    ctx.waitUntil(dispose());
  }
};
