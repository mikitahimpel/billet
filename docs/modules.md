# Feature modules

**Status:** the owner's rule from 2026-12-04: games, quizzes, tier lists and features like them are
modules on the backend and in the app, easy to add and easy to remove, because they are experiments
that may be dropped. This page is the contract a module keeps, the steps to add or remove one, and
how far today's features are from it. [Tier lists](tier-lists.md) is the reference module; the
registry is built before it ([Plan](#migration-plan)).

## The contract

A module is one feature for the pair (a game, a quiz, tier lists). It owns everything that is only
its own, and plugs into each layer at **one registration point**: one line in one list. Removing it
deletes its folders, those lines and nothing else, plus one migration that drops its tables.

| Layer | The module owns | It plugs in at (one line each) |
| --- | --- | --- |
| Contracts (TS) | `packages/contracts/<module>`: schemas, routes, events with their rules and admin labels, pure rules. Depends on `effect` only, so the shared packages can list it without a cycle | `packages/contracts/domain/src/feature-modules.ts` |
| Backend | `packages/backend/<module>`: service, routes, repository and access interfaces, its flag spec, tests | — |
| Platform | `packages/backend/platform/src/modules/<module>.ts`: the live repository, the access answered from flags, pairing and Plus, the route layer, the deletion hooks; its tables in `src/modules/<module>-schema.ts` and its migrations | `packages/backend/platform/src/feature-modules.ts` |
| Swift contracts | `<Module>Interface` target: the wire types, the client over `Transport`, the machine and pure rules, the copy. Foundation only, tested on the pc | `packages/ios/features/Package.swift`: the `modules` list |
| iOS feature | `Feature<Module>` target: the views, the model, the Us card and its sheet | the same list |
| App | `apps/ios/Nooki/Modules/<Module>Module.swift`: makes the model from `Backend`, gives its card, its play place line and its sheet | `apps/ios/Nooki/Modules/AppModules.swift` and the module's two targets in `project.yml` |
| Docs | `docs/<module>.md`; its rows in [analytics.md](analytics.md) and [privacy.md](privacy.md) | — |

### What a registration gives

**Contracts** (`FeatureContract`):

| Field | Becomes |
| --- | --- |
| `routes` | spread into `routes` in `contracts-http-api`, so the route pin test and the Swift mirror see them |
| `events` | name, `ClientEventRule` and admin label each; spread into `ClientEventName`, `clientEventRules`, the admin's labels |
| `area` | the admin's feature area (key, label, its event names) |

**Platform** (`PlatformModule`):

| Field | Becomes |
| --- | --- |
| `key` | the module's name, used in logs and the admin |
| `flags` | `ExperimentSpec`s, added to the flags registry (the app still lists a flag in `RemoteFlags.swift` only when it reads it) |
| `routes(env)` | a route layer with the module's own services already provided, merged into the API; it may need only `ModuleShared`: `AuthService`, `FlagsService`, `PairingRepository`, `PlusGate`, `PlusService`, `PaymentsConfig`, `MediaStore`, `Metrics`, `PartnerPush` |
| `hooks(env).pairEnded(pairId, members)` | run by `PairingObserverLive.unpaired`, after the room is gone |
| `hooks(env).accountDeleted(userId, pairs)` | run by `AccountDeletion` before the account's rows are erased, with every pair it was in. A module's user-keyed tables also cascade from `users` |

Shared platform services built for modules, not for one feature:

- **`PartnerPush`** (`backend-modules`): sends one alert to a member's devices (thread, title, body, collapse id), one
  try, dead tokens dropped. For a turn ("your turn"), never for selling.
- **Module access**: a module answers 404 for every route while its flag is off for the caller's
  pair; the dev stage ignores the flag; a caller with no pair counts only when the flag is on for
  everyone. Each module's access layer in the platform keeps this rule, as the quiz's
  `QuizAccessLive` wrote it; a shared helper follows once two modules repeat it.
- **Plus**: `plusFor(user, pair, appVersion)` gives `active` / `offered` / `closed`, as the quiz.

**App** (`AppModule`):

| Member | Becomes |
| --- | --- |
| `make(backend)` | the module's model, kept by `ServerSession` in its `modules` store, keyed by the module |
| `usCard(context)` | a card in the Us tab's Games section, above the posters, or none |
| `playLine(context)` | a line in the play place, or none |
| `sheet(context)` | the full-screen sheet the card and the line open |

`context` carries the `HomeState` facts a module may read (partner name, paired, the Plus sheet
maker, the invite action), never `HomeState` itself, so a module never reaches into the app.

### Rules

- A module is reached only through its registration. No shared file names a module's types: not
  `UsView`, `UsHost`, `PlayPlace`, `ServerSession`, `Backend`, `api-fetch.ts`, `metrics.ts`,
  `experiments.ts`, `admin-event-labels.ts`, `account-repository-live.ts` or
  `pairing-observer-live.ts`.
- A module's tables have the module's prefix (`tier_`), are keyed by pair or user, and have no
  foreign key from a shared table. D1 migrations only ever add: removing a module adds a migration
  that drops its tables.
- A module's flag is its own and off on stage and prod; nothing of it shows while it is off.
- New routes only; no response shape that app 1.0 decodes changes. Errors use the existing
  `ApiError` cases.
- Events are named `<Module>…`, rules and labels in the module's contracts; privacy.md and
  analytics.md list them under the module's heading.
- A module never imports another module; shared needs go into the platform services above.

## Add a module

1. Write `docs/<module>.md`: screens, copy, data, flag, events, deletion.
2. `packages/contracts/<module>`: schemas, `routes`, `events`, `area`, rules, tests. Add its
   `FeatureContract` to `feature-modules.ts`.
3. `packages/backend/<module>`: service, routes, repository and access interfaces, the flag spec,
   tests with in-memory layers.
4. Platform: `src/modules/<module>.ts` and `<module>-schema.ts`; `pnpm db:generate` for its
   migration; add the `PlatformModule` to `feature-modules.ts`; add the tables to the schema drift
   test's list.
5. Swift: `<Module>Interface` and `Feature<Module>` targets with tests; add them to the `modules`
   list in `Package.swift`.
6. App: `<Module>Module.swift`; one line in `AppModules.swift`; the two targets in `project.yml`.
7. analytics.md and privacy.md rows; `pnpm turbo run lint typecheck test`, `scripts/pc-test.sh
   --all`, the PR's iOS run.

## Remove a module

Tier lists as the example. Delete the folders, then these lines, then add one migration:

| Where | What goes |
| --- | --- |
| `packages/contracts/tiers/`, `packages/backend/tiers/` | the folders |
| `packages/backend/platform/src/modules/tiers.ts`, `tiers-schema.ts` | the files |
| `packages/contracts/domain/src/feature-modules.ts` | `import { tiersContract } …` and `tiersContract,` |
| `packages/backend/platform/src/feature-modules.ts` | `import { tiersModule } …` and `tiersModule,` |
| `packages/backend/platform/test/schema-drift.test.ts` | the module's line in `moduleTables` |
| `packages/contracts/domain/package.json`, `packages/backend/platform/package.json` | the workspace dependency |
| `packages/ios/features/Sources/TiersInterface/`, `FeatureTiers/`, `Tests/TiersInterfaceTests/` | the folders |
| `packages/ios/features/Package.swift` | `.module("Tiers"),` in `modules` |
| `apps/ios/Nooki/Modules/TiersModule.swift` | the file |
| `apps/ios/Nooki/Modules/AppModules.swift` | `TiersModule(),` |
| `apps/ios/project.yml` | `FeatureTiers,` and `TiersInterface,` |
| `packages/backend/platform/migrations/directory/<now>_drop_tiers/` | new: `DROP TABLE tier_lists; DROP TABLE tier_games; DROP TABLE tier_themes;` |
| `docs/tier-lists.md`, its rows in analytics.md and privacy.md | the doc and the rows |
| the flag | stays in D1 and the admin as ended; its key is never reused |
| `pnpm-lock.yaml`, `packages/contracts/fixtures` route pin | regenerated |

Its routes, events, admin labels, flag, push kind and deletion hooks go with the two registry
lines. Tests prove it: `feature-modules.test.ts` in `contracts-domain` and in `platform` build the events,
routes, flags and hooks with a module and without it and check nothing of it remains; the route
pin test pins every module's routes; the schema drift test lists every module's tables.

## How far today's features are

Read on `main` at `0b9d1620`. "Scattered" counts the shared files a feature's own types or names
appear in, outside its own folders.

| Feature | Contracts | Backend context | Storage | Flag | App wiring | Deletion | Distance |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Couple quiz | `contracts-flows` (shared with web flows) | `backend-quiz`, own | D1 `quiz_answers` | `pair-report`, server-gated | `Backend`, `ServerSession`, `UsGames`, `UsQuiz`, `project.yml`, `Package.swift`; events in `metrics.ts`, labels in admin | account batch line; no unpair hook (old answers never count) | **near**: move routes, events, layer and deletion onto the registry |
| Two keys | `contracts-domain/pair-game` (a kind) | pair room move log, shared with puzzles | pair room | `two-keys` + Labs default | `PlayPlace`, `UsGames`, `UsView`, `UsHost`, `GamePoster`, `PuzzleLink`, `RemoteFlags` | the room's | **medium**: the move log is a shared game engine; Two keys becomes an app module over it |
| Sudoku, A way up | the same | the same | pair room | `pair-puzzles` | the same files | the room's | medium, with Two keys |
| Who knows who | `contracts-domain/guess` | in `notes` and the pair room | pair room | none | `ServerSession`, `UsGames`, `UsView`, `UsHost`, push lanes | the room's | **far**: lives in the room's decide and push lanes |
| Draw & guess | `contracts-domain/riddle` | `notes` + room | pair room | none | the same, plus Labs | the room's | far |
| Pick tonight | `contracts-domain/pick-tonight` | `notes` + room, `titles` | pair room | `pick-tonight` | `UsView`, `UsHost`, `RemoteFlags`, push lane | the room's | far |
| The mystery (story) | `contracts-domain/story` | `notes` + room | pair room | `story` | Home, Labs, `RemoteFlags` | the room's | far |
| Hide & seek, Cat school | domain | `notes` + room | pair room | `mischief`, `cat-school` | Home, room, Labs | the room's | far; the cat-bound ones stay core |
| Fold, Pack, Night raid | none | none | none | Labs only | `PlayPlace`, Labs | none | **near**: app modules with no backend layer |

The pair room features are far because a room feature is a store, a branch in the room's
`decide`, a push lane and a socket frame inside one Durable Object. A module there needs a room
registry too (stores, commands, lanes, `forget`), which is its own step below.

## Migration plan

Small PRs, each behind no new flag, each leaving every feature working.

| # | PR | Size | Machine |
| --- | --- | --- | --- |
| 1 | **Registry.** `feature-modules.ts` in contracts and platform, `PlatformModule`, `FeatureContract`, `FeatureHooks`, `PartnerPush`; routes, events, labels, flags, account and pair deletion built from the lists; the removal tests. No feature moves yet (#1089) | M | host |
| 2 | **App registry.** `AppModule`, `AppModules.swift`, the Us section and the play place drawing registered cards and lines; `ModuleContext` | M | Mac |
| 3 | Tier lists, release 1, built as a module from the start ([tier-lists.md](tier-lists.md)) | L | host + Mac |
| 4 | The couple quiz onto the registry: its contract, platform module and app module; `quiz_answers` stays | S–M | host + Mac |
| 5 | Fold, Pack, Night raid as app modules (no backend) | S | Mac |
| 6 | **Room registry:** stores, commands, push lanes and `forget` of the pair room as a list; the move log games (Sudoku, A way up, Two keys) as its first users and as app modules | L | host + Mac |
| 7 | Who knows who, Draw & guess, Pick tonight, the mystery onto the room registry, one PR each | M each | host + Mac |
| — | Hide & seek and Cat school stay core while the cat is their mechanic | — | — |

1 and 2 come before tier lists; 4 to 7 after it, in any order, one at a time.
