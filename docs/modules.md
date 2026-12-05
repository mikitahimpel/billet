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
| Platform | `packages/backend/platform/src/modules/<module>.ts`: the live repository, the access answered from flags, pairing and Plus, the route layer, the deletion hooks | `packages/backend/platform/src/feature-modules.ts` |
| D1 schema | `src/modules/<module>-schema.ts`: its tables, importing nothing but drizzle and the directory's tables; its migrations | `packages/backend/platform/src/database-schema.ts`: `export * from "./modules/<module>-schema.ts";` |
| Swift contracts | `<Module>Interface` target: the wire types, the routes as data, the events (`EventName`), the machine and pure rules, the copy. Value types only (no `Transport`), tested on the pc | `packages/ios/features/Package.swift`: the `modules` list |
| iOS feature | `Feature<Module>` target: the client over `Transport`, the model, the views, the Us card and its sheet | the same list |
| App | `apps/ios/Nooki/Modules/<Module>Module.swift`: an `AppModuleEntry` that makes the model from `ModuleHTTP`, gives its card, its play place line and its sheet | `apps/ios/Nooki/Modules/AppModules.swift` and the module's two targets in `project.yml` |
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
| `routes(env, shared)` | a route layer, merged into the API with the module's own services provided; `shared` holds the platform's services a module may use: `FlagsService`, `PairingRepository`, `PlusGate`, `PlusService`, `MediaStore`, `PartnerPush`, `Metrics` |
| `pairEnded(env, pairId, members)` | run by `PairingObserverLive.unpaired`, after the room is gone |
| `accountTables` | `DELETE FROM <table> WHERE user_id = ?` statements, run by account deletion in its batch |
| `pushKinds` | the thread ids it sends, so the notification extension's allow list and the tests see them |

Shared platform services built for modules, not for one feature:

- **`PartnerPush`**: sends one alert to a member's devices (thread, title, body, collapse id), one
  try, dead tokens dropped. For a turn ("your turn"), never for selling.
- **Module access**: a module answers 404 for every route while its flag is off for the caller's
  pair; the dev stage ignores the flag; a caller with no pair counts only when the flag is on for
  everyone. `moduleOpen(key)` in the platform gives this rule once, as the quiz's `QuizAccessLive`
  wrote it.
- **Plus**: `plusFor(user, pair, appVersion)` gives `active` / `offered` / `closed`, as the quiz.

**App** (`AppModuleEntry` in `AppModules.all`, making an `AppModule`):

| Member | Becomes |
| --- | --- |
| `key` | the same as the contracts' key; the play place line's UI test identifier (`play-<key>`) |
| `events` | the module's `EventName`s, mirroring its contract's `events`; the saved event queue decodes them after a relaunch, and no other name outside the core's `ClientEventName` |
| `make(http, events)` | the module's model, made once per server session by `ServerSession.modules(events:)` from `ModuleHTTP` (the signed-in `HTTPService` and token); a build without a server has none |
| `usCard(context, open)` | a card in the Us tab, under the couple quiz's card and above the games' posters, or none |
| `playLine(context)` | a line on the play place's sheet, or none; its `news` makes the place glow until seen |
| `sheet(context)` | the sheet the card and the line open |
| `appeared()`, `closed()` | the Us tab came on screen or the pair changed; the module's sheet went down |

`context` (`ModuleContext`) carries the facts of Home a module may read: the partner's name, whether
the phone is paired, the event reporter and the Plus sheet (placement `games`). Never `HomeState`
itself, so a module never reaches into the app. A module reports its events with
`events(TiersEvents.opened)`: an `EventName` with its rule, declared in its interface target.

### Rules

- A module is reached only through its registration. No shared file names a module's types: not
  `UsView`, `UsHost`, `PlayPlace`, `ServerSession`, `Backend`, `api-fetch.ts`, `metrics.ts`,
  `experiments.ts`, `admin-event-labels.ts`, `account-repository-live.ts` or
  `pairing-observer-live.ts`.
- A module's tables have the module's prefix (`tier_`), are keyed by pair or user, and have no
  foreign key from a shared table. D1 migrations only ever add: removing a module adds a migration
  that drops its tables.
- `database-schema.ts` is the one schema the deploy (`alchemy.run.ts`), `pnpm db:generate` and the
  committed-migrations test read, through `directorySchemaEntry` in `src/schema-entry.ts`. A table
  missing from it is a table to drop: the deploy generates that drop and applies it unreviewed. So a
  module's schema file goes in there in the same change as its first migration, and
  `feature-modules.test.ts` fails when its lines and the modules' `tables` disagree.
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
4. Platform: `src/modules/<module>.ts` and `<module>-schema.ts`; add the schema file's line to
   `database-schema.ts`, then `pnpm db:generate` for its migration; add the `PlatformModule`, with
   its `tables`, to `feature-modules.ts`.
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
| `packages/backend/platform/src/database-schema.ts` | `export * from "./modules/tiers-schema.ts";` |
| `packages/contracts/domain/package.json`, `packages/backend/platform/package.json` | the workspace dependency |
| `packages/ios/features/Sources/TiersInterface/`, `FeatureTiers/`, `Tests/TiersInterfaceTests/` | the folders |
| `packages/ios/features/Package.swift` | `.module("Tiers"),` in `modules` |
| `apps/ios/Nooki/Modules/TiersModule.swift` | the file |
| `apps/ios/Nooki/Modules/AppModules.swift` | `TiersModule.entry,` |
| `apps/ios/project.yml` | `FeatureTiers,` and `TiersInterface,` |
| `packages/backend/platform/migrations/directory/<now>_drop_tiers/` | new, from `pnpm db:generate` once the line above is gone: it drops the module's tables. Review it and commit it in the same change |
| `docs/tier-lists.md`, its rows in analytics.md and privacy.md | the doc and the rows |
| the flag | stays in D1 and the admin as ended; its key is never reused |
| `pnpm-lock.yaml`, `packages/contracts/fixtures` route pin | regenerated |

Its routes, events, admin labels, flag, push kind and deletion hooks go with the two registry
lines. A test in each layer proves it: `feature-modules.test.ts` builds the API, the events and the
flags from the registry with the module left out and checks no route, event, flag or table of it
remains; `AppModulesTests` builds the Us cards with an empty list.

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
| 1 | **Registry.** `feature-modules.ts` in contracts and platform, `PlatformModule`, `FeatureContract`, `PartnerPush`, `moduleOpen`; routes, events, labels, flags, account and pair deletion built from the lists; the removal tests. No feature moves yet | M | host |
| 2 | **App registry.** `AppModule`, `AppModules.swift`, the Us section and the play place drawing registered cards and lines; `ModuleContext` | M | Mac |
| 3 | Tier lists, release 1, built as a module from the start ([tier-lists.md](tier-lists.md)) | L | host + Mac |
| 4 | The couple quiz onto the registry: its contract, platform module and app module; `quiz_answers` stays | S–M | host + Mac |
| 5 | Fold, Pack, Night raid as app modules (no backend) | S | Mac |
| 6 | **Room registry:** stores, commands, push lanes and `forget` of the pair room as a list; the move log games (Sudoku, A way up, Two keys) as its first users and as app modules | L | host + Mac |
| 7 | Who knows who, Draw & guess, Pick tonight, the mystery onto the room registry, one PR each | M each | host + Mac |
| — | Hide & seek and Cat school stay core while the cat is their mechanic | — | — |

1 and 2 come before tier lists; 4 to 7 after it, in any order, one at a time.
