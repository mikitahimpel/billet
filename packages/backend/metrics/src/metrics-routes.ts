import { Effect, Layer, Option } from "effect";
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http";
import { AuthService } from "@billet/backend-auth/auth-service";
import { principalOf, respondFailures } from "@billet/backend-auth/auth-routes";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { clientInfoOf } from "@billet/contracts-http-api/client-info";
import { serverRecordedClientEvents } from "@billet/contracts-domain/metrics";
import { acceptedEventsOf, ReportEventsBody } from "@billet/contracts-http-api/events";
import { InstallReport } from "@billet/contracts-http-api/installs";
import { routes } from "@billet/contracts-http-api/routes";
import { Metrics } from "./metrics.ts";

/** Sends each accepted event to Basin. An install's first launch has no session and goes to D1. */
export const MetricsRoutes = HttpRouter.use((router) =>
  Effect.gen(function* () {
    const metrics = yield* Metrics;
    const pairing = yield* PairingRepository;
    const principal = principalOf(yield* AuthService);

    yield* router.add(
      routes.reportEvents.method,
      routes.reportEvents.path,
      Effect.gen(function* () {
        const { userId } = yield* principal;
        const { accepted, skipped } = acceptedEventsOf(
          yield* HttpServerRequest.schemaBodyJson(ReportEventsBody),
        );
        const events = accepted.filter(({ name }) => !serverRecordedClientEvents.has(name));
        // Names and details can be anything here, so only the number is logged.
        if (skipped > 0) yield* Effect.logWarning("client events skipped", { skipped });
        if (events.length === 0) return HttpServerResponse.empty({ status: 204 });
        // A directory failure only costs the pair on these events; they are still recorded.
        const pairId = yield* pairing.findPair(userId).pipe(
          Effect.map(Option.getOrUndefined),
          Effect.catch(() => Effect.succeed(undefined)),
        );
        const { appVersion, os } = clientInfoOf(
          (yield* HttpServerRequest.HttpServerRequest).headers,
        );
        yield* metrics.recordMany(
          events.map(({ id, name, detail, value }) => ({
            userId,
            pairId,
            name,
            detail,
            value,
            client: { appVersion, os },
            eventId: id,
          })),
        );
        return HttpServerResponse.empty({ status: 204 });
      }).pipe(respondFailures),
    );

    yield* router.add(
      routes.reportInstall.method,
      routes.reportInstall.path,
      Effect.gen(function* () {
        const report = yield* HttpServerRequest.schemaBodyJson(InstallReport);
        const client = clientInfoOf((yield* HttpServerRequest.HttpServerRequest).headers);
        yield* metrics.recordInstall(report, client);
        return HttpServerResponse.empty({ status: 204 });
      }).pipe(respondFailures),
    );
  }),
).pipe(Layer.orDie);
