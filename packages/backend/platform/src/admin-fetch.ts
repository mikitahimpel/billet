import { Context, Effect, Layer } from "effect";
import { Digest, SecureRandom, Signature } from "effect/crypto";
import { FetchHttpClient, HttpRouter } from "effect/http";
import { Jwks } from "effect/jose";
import {
  accessCertsUrl,
  accessConfigOf,
  accessJwtHeader,
  AccessVerifier,
  accessVerifierLayer,
  denyAll,
  type AccessIdentity,
  type AdminIdentity,
} from "@billet/backend-admin/access";
import { adminUiAssets } from "@billet/backend-admin-ui/admin-ui-assets";
import { FlowsAdminRoutes } from "@billet/backend-admin/admin-flows";
import { ReviewAdminRoutes } from "@billet/backend-admin/admin-review";
import { AdminRoutes, CurrentAdmin, PanelEnvironment } from "@billet/backend-admin/admin-routes";
import { AdminReadRoutes } from "@billet/backend-admin/admin-read-api-live";
import { agentApiPrefix, panelApiPrefix } from "@billet/contracts-admin-api/admin-read-api";
import { Experiments, type Experiment } from "@billet/backend-flags/experiments";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { FlowEditor } from "@billet/backend-flows/flow-editor";
import { AdminDataLive } from "./admin-data-live.ts";
import { FunnelStoreLive } from "./funnel-store-live.ts";
import { ShopArtLive } from "./shop-art-live.ts";
import { ShopStoreLive } from "./shop-store-live.ts";
import { AnalyticsEngineReaderLive } from "./analytics-engine-reader-live.ts";
import { OnboardingCatalogue } from "@billet/backend-onboarding/catalogue";
import { observability } from "./observability.ts";
import { AppStatusStoreLive } from "./app-status-live.ts";
import { FlagConfigRepositoryLive } from "./flag-config-repository-live.ts";
import { FlagsRepositoryLive } from "./flags-repository-live.ts";
import { FlowRunStoreLive } from "./flow-run-store-live.ts";
import { FlowStoreLive } from "./flow-store-live.ts";
import { PairingRepositoryLive } from "./pairing-repository-live.ts";
import { ReviewServiceLive } from "./review-live.ts";
import type { WorkerEnv } from "./worker-env.ts";

/** Everything under it is behind the Access check. */
export const isAdminPath = (pathname: string) =>
  pathname === "/admin" || pathname.startsWith("/admin/");

const contentSecurityPolicy = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self'",
  "connect-src 'self'",
  "img-src 'self' data:",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join("; ");

const securityHeaders = {
  "content-security-policy": contentSecurityPolicy,
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "cross-origin-opener-policy": "same-origin",
  "cross-origin-resource-policy": "same-origin",
  "cache-control": "no-store",
  "x-robots-tag": "noindex",
};

const withSecurity = (response: Response): Response => {
  const headers = new Headers(response.headers);
  for (const [name, value] of Object.entries(securityHeaders)) headers.set(name, value);
  return new Response(response.body, { status: response.status, headers });
};

const forbidden = () =>
  withSecurity(
    new Response("Forbidden", { status: 403, headers: { "content-type": "text/plain" } }),
  );

// No redirects, as for Apple's keys (apple-identity-live.ts); Cloudflare caches only a successful
// answer, for 10 minutes.
const remoteKeys = (url: string): Layer.Layer<Jwks.Jwks> =>
  Jwks.layerRemote({ url }).pipe(
    Layer.orDie,
    Layer.provide(
      FetchHttpClient.layer.pipe(
        Layer.provide(
          Layer.succeed(FetchHttpClient.RequestInit, {
            redirect: "manual",
            cf: { cacheEverything: true, cacheTtlByStatus: { "200-299": 600, "300-599": 0 } },
          }),
        ),
      ),
    ),
  );

const signature = Signature.layerWebCrypto.pipe(Layer.provide(SecureRandom.layerWebCrypto));

export interface AdminOptions {
  readonly experiments: ReadonlyArray<Experiment>;
  readonly accessKeys?: Layer.Layer<Jwks.Jwks>;
  /** So the panel's spans and logs join the request span (observability.ts). */
  readonly context?: Context.Context<never>;
}

/** Fails closed: no configuration, no header, or any doubt about the token is `undefined`. */
export const verifyAccess = async (
  request: Request,
  env: WorkerEnv,
  accessKeys?: Layer.Layer<Jwks.Jwks>,
  context: Context.Context<never> = Context.empty(),
): Promise<AccessIdentity | undefined> => {
  const config = accessConfigOf(env.ACCESS_TEAM_DOMAIN, env.ACCESS_AUD, env.ACCESS_AGENT_AUD);
  const verifier =
    config === undefined
      ? denyAll
      : accessVerifierLayer(config).pipe(
          Layer.provide(
            Layer.mergeAll(accessKeys ?? remoteKeys(accessCertsUrl(config)), signature),
          ),
        );
  const token = request.headers.get(accessJwtHeader);
  return Effect.runPromiseWith(context)(
    Effect.gen(function* () {
      const access = yield* AccessVerifier;
      return yield* access.verify(token);
    }).pipe(
      Effect.provide(verifier),
      Effect.tapError(({ reason }) => Effect.logWarning("admin access denied", reason)),
      Effect.orElseSucceed(() => undefined),
      Effect.catchCause((cause) =>
        Effect.logError("admin access check failed", cause).pipe(Effect.as(undefined)),
      ),
      Effect.provide(observability(env)),
    ),
  );
};

/** A write from another site must not ride the Access cookie; browsers send `Origin` on those. */
const isSameOriginWrite = (request: Request) => {
  if (request.method === "GET" || request.method === "HEAD") return true;
  const origin = request.headers.get("origin");
  const site = request.headers.get("sec-fetch-site");
  return origin === new URL(request.url).origin && (site === null || site === "same-origin");
};

const panelPrefix = "/admin/";
const panelPage = `${panelPrefix}index.html`;
/** Where the panel was served while the old one still had `/admin`; bookmarks still point here. */
const formerPrefix = "/admin/next";

/** The panel: its hashed files, and its page for every other path, which it routes itself. A
 * missing hashed file is a 404, so a stale tab reloads instead of running the page as script. */
const panelAsset = (pathname: string) => {
  const file = adminUiAssets[pathname] ?? adminUiAssets[panelPage];
  if (pathname.startsWith(`${panelPrefix}assets/`) && adminUiAssets[pathname] === undefined) {
    return undefined;
  }
  return file === undefined
    ? undefined
    : withSecurity(new Response(file.body, { headers: { "content-type": file.type } }));
};

const isFormerPath = (pathname: string) =>
  pathname === formerPrefix || pathname.startsWith(`${formerPrefix}/`);

/** The Overview's former path; it is the panel's root now. */
const formerOverview = "overview";

/** `/admin/next/flags/x?y` → `/admin/flags/x?y`, permanently. */
const redirectFromFormer = (url: URL) => {
  const path = url.pathname.slice(formerPrefix.length).replace(/^\//, "");
  const rest = path === formerOverview ? "" : path;
  const target = new URL(`${panelPrefix}${rest}${url.search}`, url.origin);
  return withSecurity(Response.redirect(target.toString(), 301));
};

const dataLayer = (env: WorkerEnv, experiments: ReadonlyArray<Experiment>) =>
  Layer.mergeAll(
    PairingRepositoryLive(env.DB),
    FlagsRepositoryLive(env.DB),
    FlagConfigRepositoryLive(env.DB, caches.default),
    AdminDataLive(env.DB),
    FunnelStoreLive(env.DB),
    ShopStoreLive(env.DB),
    ShopArtLive(env.MEDIA),
    AnalyticsEngineReaderLive({
      accountId: env.ANALYTICS_ACCOUNT_ID,
      token: env.ANALYTICS_READ_TOKEN,
      stage: env.STAGE,
      stack: env.STACK,
    }),
    OnboardingCatalogue.seed,
    Experiments.with(experiments),
    AppStatusStoreLive(env.STATUS),
    Digest.layerWebCrypto,
  );

const adminLayer = (env: WorkerEnv, experiments: ReadonlyArray<Experiment>, admin: AdminIdentity) =>
  Layer.mergeAll(
    Layer.mergeAll(AdminRoutes, AdminReadRoutes(panelApiPrefix)).pipe(
      Layer.provide(
        Layer.mergeAll(
          FlagsService.layer,
          Layer.succeed(CurrentAdmin, admin),
          Layer.succeed(PanelEnvironment, { name: env.STAGE || "unknown" }),
        ).pipe(Layer.provideMerge(dataLayer(env, experiments))),
      ),
    ),
    ReviewAdminRoutes.pipe(
      Layer.provide(
        Layer.mergeAll(ReviewServiceLive(env, experiments), Layer.succeed(CurrentAdmin, admin)),
      ),
    ),
    FlowsAdminRoutes.pipe(
      Layer.provide(
        Layer.mergeAll(
          FlowEditor.layer.pipe(
            Layer.provide(Layer.mergeAll(FlowStoreLive(env.DB), FlowRunStoreLive(env.DB))),
          ),
          Layer.succeed(CurrentAdmin, admin),
        ),
      ),
    ),
  );

const agentLayer = (env: WorkerEnv, experiments: ReadonlyArray<Experiment>) =>
  AdminReadRoutes(agentApiPrefix).pipe(
    Layer.provide(FlagsService.layer.pipe(Layer.provideMerge(dataLayer(env, experiments)))),
  );

const route = async (
  layer: Layer.Layer<never, never, HttpRouter.HttpRouter>,
  request: Request,
  ctx: ExecutionContext,
  context: Context.Context<never>,
) => {
  const { handler, dispose } = HttpRouter.toWebHandler(layer, { disableLogger: true });
  try {
    return withSecurity(await handler(request, context));
  } finally {
    ctx.waitUntil(dispose());
  }
};

/** Checked before routing: one bare 403 for any path; agents may only GET agent routes. */
export const respondAdmin = async (
  request: Request,
  env: WorkerEnv,
  ctx: ExecutionContext,
  options: AdminOptions,
): Promise<Response> => {
  const context = options.context ?? Context.empty();
  const identity = await verifyAccess(request, env, options.accessKeys, context);
  if (identity === undefined) return forbidden();
  const url = new URL(request.url);
  const { pathname } = url;

  if (identity.kind === "agent") {
    if (request.method !== "GET" || !pathname.startsWith(`${agentApiPrefix}/`)) return forbidden();
    await Effect.runPromiseWith(context)(
      Effect.logInfo("admin agent read").pipe(
        Effect.annotateLogs({ commonName: identity.commonName, pathname }),
        Effect.provide(observability(env)),
      ),
    );
    return route(agentLayer(env, options.experiments), request, ctx, context);
  }

  if (!isSameOriginWrite(request)) return forbidden();
  if (request.method === "GET") {
    if (isFormerPath(pathname)) return redirectFromFormer(url);
    if (!pathname.startsWith("/admin/api/")) {
      const page = panelAsset(pathname);
      if (page !== undefined) return page;
    }
  }
  if (!pathname.startsWith("/admin/api/")) {
    return withSecurity(new Response("Not found", { status: 404 }));
  }
  return route(
    adminLayer(env, options.experiments, { email: identity.email }),
    request,
    ctx,
    context,
  );
};
