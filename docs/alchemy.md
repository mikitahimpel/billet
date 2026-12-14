# Alchemy (infrastructure as code)

billet declares its Cloudflare infrastructure with [Alchemy](https://alchemy.run) v2 in the root
[`alchemy.run.ts`](../alchemy.run.ts). Alchemy v2 is a different library from v1 (it is built on
Effect v4), so older posts do not apply. Check the `.d.ts` files in `node_modules/alchemy` and
`node_modules/@alchemy.run/cloudflare`.

## Versions

- `alchemy`, `@alchemy.run/cloudflare` and `@alchemy.run/drizzle` are `2.0.0-beta.84`, exact-pinned in
  the pnpm catalog. `drizzle-orm` and `drizzle-kit` are exact-pinned to `1.0.0-rc.5-ab785fc`, the build
  `@alchemy.run/drizzle` peers on. It is a release candidate. Upgrade all of them together.
- The root tooling uses the `infra` catalog: `effect` and `@effect/platform-node` `4.0.6`. Alchemy
  beta.84 imports `effect/Crypto`, which effect 4.1 renamed to `effect/crypto`, so it crashes on the
  `4.1.1` used by the rest of the repo. A pnpm override pins `@effect/platform-node-shared` to
  `4.0.6` for the same reason. Only the root uses these. Drop the catalog and the override when
  Alchemy supports effect 4.1. `@effect/sql-d1` then also stops warning about its `effect` peer at the
  root. That warning is harmless while the root imports `@alchemy.run/drizzle/Schema` and
  `/Providers`, not the package root.

## What the stack declares

| Logical id | Resource | Binding on `Api` |
| --- | --- | --- |
| `DirectorySchema` | `Drizzle.Schema`, the D1 tables and their migrations | |
| `Database` | `Cloudflare.D1.Database`, the cross-couple directory | `DB` |
| `Media` | `Cloudflare.R2.Bucket`, private: no public access, no custom domain | `MEDIA` |
| `Titles` | `Cloudflare.KV.Namespace`, TMDB's answers (`tmdb:`) and what we read from Wikidata (`wd:`) for the To watch list ([titles-source.md](titles-source.md)) | `TITLES` |
| `PairRoom` | `Cloudflare.DurableObject`, SQLite-backed, one object per couple | `PAIR_ROOM` |
| `Events` | `Cloudflare.AnalyticsEngine.Dataset`, dataset `<stack>_<stage>_events` | `EVENTS` |
| `Analytics` | `Cloudflare.R2.Bucket` holding the Basin catalog and the `analytics.events` table | `BASIN_BUCKET` (its name) |
| `AnalyticsCatalog` | `Cloudflare.Basin.Catalog`, the Iceberg catalog on `Analytics` | |
| `EventStream` | `Cloudflare.Basin.Stream`, the event columns (`eventColumns` in alchemy.run.ts) | `EVENT_STREAM` |
| `EventTable` | `Cloudflare.Basin.Sink`, writes `analytics.events` through the catalog, a file every 60 s | |
| `EventPipeline` | `Cloudflare.Basin.Pipeline`, `INSERT INTO` the sink `SELECT * FROM` the stream | |
| `Api` | `Cloudflare.Worker`, `main: ./apps/api/src/worker.ts`, static assets from `./apps/api/public`, custom domain `API_DOMAIN` when set | `ASSETS` |

- `Events` is only a binding: Analytics Engine creates the dataset on the first write, so there is
  nothing to provision and nothing to destroy. The row layout is in
  [experiments.md](experiments.md#analytics-engine).
- The five Basin resources are made only when the deploy has `BASIN_CATALOG_TOKEN`
  ([analytics.md](analytics.md#basin)); without it the Worker counts events in D1 alone. A
  stream's schema and a sink cannot change in place: a new column is a new stream, sink and table.
- `Api` has a cron, every 5 minutes, for the one-off copy of D1's event counters into Basin
  ([analytics.md](analytics.md#backfill)). Once the copy is done a run is one D1 read.
- `Api` is an async Worker: a plain module that exports `fetch` and the `PairRoom` class. The Worker
  code never imports `alchemy` or `@alchemy.run/*` (see [Drizzle](#drizzle)).
- `Api`'s static assets are served assets-first: a path that matches a file in `apps/api/public`
  is answered by Cloudflare's asset layer without running the Worker, and every other path reaches
  the Worker. The folder has no `index.html`, so `/`, `/v1/*`, `/admin` and `/i/*` stay the
  Worker's. `_headers` there sets the cache rules. The Worker doesn't read the `ASSETS` binding, so
  `worker-env.ts` leaves it out. `alchemy dev` serves the folder the same way.
- `apps/api` is the composition root only. The Durable Object class, `respondApi` and the
  binding types live in `packages/backend/platform`, the only place that touches bindings. The
  binding types in `worker-env.ts` and `env` in `alchemy.run.ts` must stay in step.
- The `PairRoom` rules live in `packages/backend/pair-room`. `/v1/` serves the auth, pairing, notes and
  media routes, and anything else answers the placeholder that the deploy smoke test reads.
- Physical names derive from the stack, the stage and the logical id, with a random tail
  (`<stack>-Database-<stage>-<hash>`); only the Worker's is set by hand, so its address reads well
  ([Worker name](#worker-name)). Nothing personal is committed. The Cloudflare account comes from
  `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN`, read only by a real deploy.

### Stack name

The stack name is `ALCHEMY_STACK`, default `ourio`. It prefixes every physical name, names the
state database `<stack>-alchemy-state` and the dataset `<stack>_<stage>_events`, and is bound to
the Worker as `STACK`, which answers `/` with `{"service":"<stack>-api","status":"ok"}` and tells
the admin's trends which dataset to read. Every stage is `ourio`: dev is Worker `ourio-api-dev`
and dataset `ourio_dev_events`, prod is `ourio-api` and `ourio_prod_events`, both keep their state
in the D1 `ourio-alchemy-state`, and `/` answers `ourio-api` on each. The deploy workflow sets
`ALCHEMY_STACK=ourio` explicitly, so its smoke test and the deploy can never disagree. Lowercase
letters and digits only; the stack file refuses anything else before planning.

A different stack name is a different stack with its own state: nothing of the other one is
touched or recreated. `dev` was first deployed as `billet`, so the switch to `ourio` orphaned those
resources: the Worker `billet-api-dev-<hash>`, its D1, R2, KV and Durable Objects, the dataset
`billet_dev_events` and the state D1 `billet-alchemy-state` stay in the account, unmanaged, until
someone deletes them in the dashboard (or runs `ALCHEMY_STACK=billet pnpm exec alchemy destroy
--stage dev`, which the state D1 still describes). Their data does not move. TestFlight builds
already installed keep talking to the old `billet-api-dev` host until `testflight.yml`'s
`server` hosts name the new Worker and a new build ships ([testflight-ci.md](testflight-ci.md)); the agents' `~/.config/billet/admin.env` and the Access
applications in front of `/admin` ([admin.md](admin.md)) name the host too.

### Worker name

Alchemy names a resource `<stack>-<id>-<stage>-<hash>`, the hash from a random instance id kept in
the state, so the generated Worker name was `ourio-api-dev-<hash>` and its `workers.dev` address
unreadable. `Cloudflare.Worker` takes a `name` prop instead (`WorkerProps.name`, "Worker name
override"), and the stack sets it from `apiWorkerName(stack, stage)` in
`packages/backend/platform/src/service-names.ts`: `<stack>-api` on prod, `<stack>-api-<stage>`
on every other stage. So prod answers on `https://ourio-api.<account-subdomain>.workers.dev` and
dev on `https://ourio-api-dev.<account-subdomain>.workers.dev`, and prod's address is the service
name `/` answers. The other resources keep their generated names: nothing reads them by name.

An explicit name that differs from the deployed one **replaces** the Worker: Alchemy uploads a
new script, moves the `workers.dev` subdomain, the custom domain and the routes to it, and deletes
the old script. A replaced Worker would lose its Durable Object namespaces, with every room in
them, so `PairRoom` and `DemoRoom` declare `transferredFrom: "Api"`: on the deploy that renames the
script, Alchemy finds the former host by the Worker's logical id (the old script's ownership
tags), ships Cloudflare's `transferred_classes` migration, and the rooms move with their data. On a
stage with nothing to move (a fresh stage, or once the transfer has happened) the declaration is
inert and stays in place. So the first `dev` deploy after this change turns `ourio-api-dev-<hash>`
into `ourio-api-dev`, keeping the rooms: afterwards the hosts in `testflight.yml`, the
agents' `~/.config/billet/admin.env` and the Access applications in front of `/admin`
must name the new host, like after the `billet` to `ourio` switch above. Prod has not been deployed
with the generated name, so its first deploy creates `ourio-api` outright.

## Drizzle

`packages/backend/platform` uses the official Effect drivers directly: `drizzle-orm/effect-d1` in
`directory-database.ts` and `drizzle-orm/effect-sqlite-do` in `room-database.ts`. Alchemy only does
infrastructure, including the D1 migrations.

### Why not `Drizzle.DurableObject`

The first design used `Cloudflare.SqlMigrations` and `Drizzle.DurableObject`. They need an
Effect-native `Cloudflare.DurableObject`, and the Alchemy CLI loads that class in Node. On effect 4.1.1
it loads `@alchemy.run/cloudflare`, which reaches the `effect/Crypto` import in
`alchemy/lib/Auth/OAuthFlow.js` and crashes with `Cannot find module .../effect/dist/Crypto.js`.

`Drizzle.D1` and `Drizzle.DurableObject` do run in a plain Worker, but the second one then needs
`DurableObjectState` provided by hand. That is the wrapper this design avoids, and it adds Alchemy
modules to the bundle. With the direct drivers the Worker bundle has no `alchemy` or `@alchemy.run`
source, and every `effect` source is 4.1.1. Revisit this when Alchemy supports effect 4.1.

### Migrations

Change a schema, then run `pnpm db:generate` and commit the result. A test fails if a schema has no
committed migration. drizzle-kit may ask about renames or data loss, so run it in a terminal. To add
tables and drop one in a change without that prompt, generate the additions first and the drop second.

| | D1 | Durable Object SQLite |
| --- | --- | --- |
| Schema | `src/database-schema.ts`: `directory-schema.ts` and every module's (`src/schema-entry.ts`) | `src/room-schema.ts` |
| Files | `migrations/directory/` | `migrations/room/` |
| Generated with | `drizzle-kit generate --config drizzle.directory.config.ts` | `--dialect sqlite --driver durable-sqlite` |
| Applied by | `alchemy deploy` | `openRoomDatabase`, called when the object activates |
| History table | `__alchemy_migrations` | `__drizzle_migrations` |

- The Alchemy docs do not say how Durable Object files are made. `--driver durable-sqlite` adds a
  `migrations.js` that imports each `.sql` file. Alchemy's bundler imports `.sql` as text, so no
  codegen is needed. The test config has a small plugin that does the same. `migrations.d.ts` is
  written by hand and stays when the files are regenerated.
- If a schema change has no migration, `Drizzle.Schema` generates one during the deploy and applies it
  unreviewed, a `DROP TABLE` too when a table vanished from the schema it reads. The test plans
  against the same entry the deploy uses (`directorySchemaEntry`), so that fails CI instead.
- A recorded migration with no committed file stops every later deploy (Alchemy refuses a rewritten
  history). A migration a deploy generated and applied is therefore committed byte for byte, as
  `20261205013306_slim_dreadnoughts` was, and undone by a forward migration after it.

`PairRoom` itself does not use `openRoomDatabase` yet: `pair-room-sqlite-store.ts` still runs its own
hand-written migrations until #67 moves it to Drizzle. The two histories are separate tables, so they
do not collide.

### When a Durable Object migration fails

Call `openRoomDatabase` inside `blockConcurrencyWhile`, in the constructor, so no request gets in first.
All pending migrations run in one transaction, so a failure leaves the schema as it was. The object
then resets, the request fails, and every later request retries and fails the same way. Data is safe,
but that room is down until a fixed migration ships.

- Objects migrate one by one as they activate. A bad migration breaks each room when it is next used,
  not at deploy time.
- Never edit a migration that has shipped. The history stores names, with no content hash, so an
  object that has applied it will not notice. Ship a new migration instead.

## Stages and state

- **Local** (`alchemy dev`): every resource runs on a local simulator, with no Cloudflare calls and no
  credentials. State is in the gitignored `.alchemy/` folder.
- **`dev` and `prod`** (`alchemy deploy --stage <stage>`): real Cloudflare resources. State is kept in
  a D1 database named `<stack>-alchemy-state` (`ourio-alchemy-state` for both,
  [Stack name](#stack-name)), in the same account, through
  [`alchemy-d1-state.ts`](../alchemy-d1-state.ts). It is created on first use, is not part of the
  stack (so `destroy` keeps it) and holds Worker secrets in plaintext, like the local store.
- `Cloudflare.state()` is not used: it keeps its token in the account's Secrets Store, which the
  deploy token should not need.
- `.alchemy` is never committed: it is in `.gitignore`, and `git ls-files | grep -cF .alchemy` must
  print `0`. The repository is public.

```sh
pnpm alchemy dev                              # local, no credentials
curl -si http://localhost:8787/               # 200 {"service":"ourio-api","status":"ok"}
ALCHEMY_STACK=billet pnpm alchemy dev         # another stack's names, still local: {"service":"billet-api",...}
```

Stop `alchemy dev` with Ctrl-C. Killing only the `pnpm` wrapper leaves Alchemy and workerd running.

## Deploying

Secrets are Proton Pass references, never values. `.env.pass` (dev, vaults `Agents` and `Ourio`) and
`.env.pass.release` (prod, vault `Ourio Release`) hold them. `.env.pass.release` is the single list
of what prod needs:

| Variable | Vault, item (prod) | Field |
| --- | --- | --- |
| `CLOUDFLARE_ACCOUNT_ID` | `Ourio Release`, `Cloudflare` | `account_id` |
| `CLOUDFLARE_API_TOKEN` | `Ourio Release`, `Cloudflare` | `api_token` |
| `APNS_KEY`, `APNS_KEY_ID` | `Ourio Release`, `Apple` | same names |
| `APPLE_SIGN_IN_KEY`, `APPLE_SIGN_IN_KEY_ID` | `Ourio Release`, `Apple` | same names |
| `ACCESS_TEAM_DOMAIN`, `ACCESS_AUD`, `ACCESS_AGENT_AUD` | `Ourio Release`, `Cloudflare Access` | `team_domain`, `aud`, `agent_aud` |
| `API_DOMAIN` | `Ourio Release`, `Cloudflare` | `api_domain` |
| `SENTRY_WORKER_DSN`, `SENTRY_AUTH_TOKEN` | `Ourio Release`, `Sentry` | same names |
| `BASIN_CATALOG_TOKEN`, `BASIN_SQL_TOKEN` | `Ourio Release`, `Cloudflare Basin` | `catalog_token`, `sql_token` |

On dev the same two are in vault `Ourio`, item `cloudflare-basin`, same fields (`.env.pass`).
`BASIN_CATALOG_TOKEN` is the sink's: an account token with Workers R2 Storage Edit and Workers R2
Data Catalog Edit; Cloudflare keeps it in the sink, and the Worker never sees it.
`BASIN_SQL_TOKEN` is the admin's: Basin SQL (Workers R2 SQL) Read and Workers R2 Data Catalog Read,
plus Workers R2 Storage Edit while Basin SQL still asks for it; the Worker sends it to
`api.sql.cloudflarestorage.com` and nowhere else.

The prod API token is its own token, separate from dev's: Account, Workers Scripts, D1 and R2, all
Edit, on this account only, plus Pipelines Edit and Workers R2 Data Catalog Edit for Basin (dev's
token needs the same two). The deploy also makes KV namespaces, an Analytics Engine dataset and
Durable Object migrations; if a deploy fails with an authentication error naming one of them, add
that permission (Workers KV Storage: Edit) to the token and rerun.

### Custom domain

`API_DOMAIN` is optional. Set to a hostname such as `api.ourio.app`, it attaches that hostname to
the Worker as a Cloudflare custom domain: Alchemy looks the zone up from the hostname's parent
labels (`api.ourio.app`, then `ourio.app`; `GET /zones?name=`), creates the DNS record and the
edge certificate, and the deploy output's `url` becomes `https://<API_DOMAIN>`. The zone must
already be in the **same Cloudflare account** as the Worker, and the token needs two more zone
permissions on it: Workers Routes: Edit and DNS: Edit. Empty (the default) changes nothing: the
Worker keeps its `workers.dev` address, and a domain attached by hand in the dashboard is left as it
is. `dev` is deployed without it; a stage can set it in the shell for one deploy
(`API_DOMAIN=api-dev.ourio.app pp run ...`) once that zone is in the account.

The four `Apple` fields are account-wide Apple keys: the APNs key (push) and the Sign in with
Apple key (`APPLE_SIGN_IN_KEY`, the `.p8` PEM, which lets the Worker revoke a user's Apple token
when they delete their account, App Store guideline 5.1.1(v)). The same `.p8` files work for every
stage, so every stage binds them (`alchemy.run.ts`); only `DEMO_ROOM` stays dev-only. A `dev` or `prod`
deploy stops before planning, naming the missing variables, if one is absent (local `alchemy dev`
needs none). Because the keys are the same, `.env.pass.release` reads
them from the item `Apple` in the vault `Ourio`, like `.env.pass`; there is no second copy to keep in
step. The Sign in with Apple key has `com.ourio.app` as its primary App ID; the Worker still accepts
tokens and revokes codes for the first app, `com.mikitahimpel.billet`, until the owner retires it.

The `dev` stage is deployed locally, by the manager, through `pp`:

```sh
PROTON_PASS_AGENT_REASON="billet deploy dev" pp run --env-file .env.pass -- pnpm exec alchemy deploy --stage dev
```

For readable stacks in Sentry, name the release and upload the bundle's source maps after it
([Crash reports](observability.md#crash-reports)):

```sh
export SENTRY_RELEASE=$(git rev-parse HEAD)
PROTON_PASS_AGENT_REASON="billet deploy dev" pp run --env-file .env.pass -- pnpm exec alchemy deploy --stage dev
PROTON_PASS_AGENT_REASON="billet dev source maps" pp run --env-file .env.pass -- scripts/upload-worker-source-maps.sh dev
```

Do not pass `--env-file` to `alchemy` itself: the file would then win over the shell, and Alchemy
would read the literal `pass://` strings.

**Prod is deployed only by the owner, only from GitHub Actions** (below). Agents never deploy prod,
never run `.env.pass.release` through `pp`, and never run the sync script.

### Deploy workflow

[`.github/workflows/deploy.yml`](../.github/workflows/deploy.yml) is manual only
(`workflow_dispatch`, stage `prod`). It never runs from a pull request or a push. It runs on a
GitHub-hosted runner in the GitHub environment `prod`, which needs the owner's approval (required
reviewer) and accepts only the `main` branch. It reads the Proton Pass items above at run time
([`.github/actions/proton-pass-env`](../.github/actions/proton-pass-env/action.yml)): the
environment holds one secret, `PROTON_PASS_PERSONAL_ACCESS_TOKEN`, a token that can only read the
items `.env.pass.release` names. The `dev` stage has no GitHub environment and does not run here.

After the install and the checks it loads the secrets, then checks that the six required ones
are present (names only) and warns about missing optional ones, runs
`pnpm turbo run lint typecheck test format:check`, then
`pnpm exec alchemy deploy --stage prod --yes --no-input`, prints the log with the `workers.dev`
address masked (public repository logs are public; every loaded value is masked, the account ID
too), smoke-tests the Worker (`https://<API_DOMAIN>` when it is set, else the `workers.dev` URL from
the log) for HTTP 200 and `"service":"ourio-api"`, and deletes the raw log in a last step. The job
sets `ALCHEMY_STACK=ourio` ([Stack name](#stack-name)), the same as the default, so the smoke test
checks the name the deploy used.

Owner steps, once. The Mac's `pp` session is the agents' session and cannot read the prod vault,
so these run in the owner's own `pass-cli` login.

1. Create the prod items in Proton Pass (the vault and field names are in the table above), and
   back up the Apple `.p8` keys in the item `Apple`: Apple shows each one only once.
2. `scripts/ci-token.sh prod` creates the token `billet-ci-prod` (one year), grants it read access
   to the vault `.env.pass.release` names (`Ourio Release`; a token with only item grants can't
   resolve `pass://<vault>/...`), and sets it as the `prod`
   environment's `PROTON_PASS_PERSONAL_ACCESS_TOKEN` through a pipe, never printing it.
   `--dry-run` lists the items. It needs `pp admin login` first (the owner's own session; each
   step asks for Touch ID) and `gh` logged in.

   | Variable | Proton item and field | Needed |
   | --- | --- | --- |
   | `CLOUDFLARE_ACCOUNT_ID` | `Ourio Release`, `Cloudflare`, `account_id` | required |
   | `CLOUDFLARE_API_TOKEN` | `Ourio Release`, `Cloudflare`, `api_token` | required |
   | `APNS_KEY` | `Ourio Release`, `Apple`, `APNS_KEY` (PEM) | required |
   | `APNS_KEY_ID` | `Ourio Release`, `Apple`, `APNS_KEY_ID` | required |
   | `APPLE_SIGN_IN_KEY` | `Ourio Release`, `Apple`, `APPLE_SIGN_IN_KEY` (PEM) | required |
   | `APPLE_SIGN_IN_KEY_ID` | `Ourio Release`, `Apple`, `APPLE_SIGN_IN_KEY_ID` | required |
   | `ACCESS_TEAM_DOMAIN` | `Ourio Release`, `Cloudflare Access`, `team_domain` | optional |
   | `ACCESS_AUD` | `Ourio Release`, `Cloudflare Access`, `aud` | optional |
   | `ACCESS_AGENT_AUD` | `Ourio Release`, `Cloudflare Access`, `agent_aud` | optional |
   | `API_DOMAIN` | `Ourio Release`, `Cloudflare`, `api_domain` | yes: the app's API host |
   | `SENTRY_WORKER_DSN` | `Ourio Release`, `Sentry`, `SENTRY_WORKER_DSN` | optional |
   | `SENTRY_AUTH_TOKEN` | `Ourio Release`, `Sentry`, `SENTRY_AUTH_TOKEN` | optional |

   The first prod deploy works without the optional ones: the Access application needs the
   deployed host first, so `/admin` stays closed until `ACCESS_*` are set. `API_DOMAIN` is required
   for prod: the app calls that host, and a deploy without it would take the custom domain off the
   Worker ([Custom domain](#custom-domain)). Without the `SENTRY_*` pair prod reports no crashes and
   uploads no source maps ([observability.md](observability.md#crash-reports)). The workflow warns
   by name. Add them later and run Deploy again; the token reads the whole vault, so a new item
   needs no new grant.
3. Actions, Deploy, Run workflow, stage `prod`. Approve the waiting run in the GitHub app or the
   run page. Then check `GET /` and `/v1/flags` on the prod host.

Rotation: change the value in Proton Pass, then run the workflow so the Worker gets the new value.
A new variable goes into `.env.pass.release` and `deploy.yml` together. The token lasts a year;
`scripts/ci-token.sh prod` renews it (the old one stops working at once).

State: the deploy keeps its state in the account's D1 database `ourio-alchemy-state`
([Stages and state](#stages-and-state)), not on the runner, so CI and a local deploy agree on what
exists. The first prod deploy creates that database if the account has none, then the prod
resources. The raw log of the first run may hold something private; read it once after the run.

## Verified and not verified

`alchemy deploy`, the D1 state store, D1 migrations and Durable Object migrations have run on the
`dev` stage, as the `billet` stack. The `ourio` stack (dev and prod), the explicit Worker name and
the Durable Object transfer it needs on dev ([Worker name](#worker-name)), the
`pass://Ourio Release/...` reference (a vault name with a space) and the workflow have not.
