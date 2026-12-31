# Journeys

A **journey** is one file that says how people move through the product and what to ask them on
the way: the steps of a funnel, how the steps are joined, how the result is cut, and the surveys
asked on a step or on leaving between two steps. One description, one engine, one admin page. A new
journey, with or without questions, is a new file in `packages/contracts/journeys/journeys/` and a
merge; no report or screen code.

The name is chosen apart from **web flows** ([web-flows.md](web-flows.md)), the quiz on the website,
which keeps `Flow`.

| Where | What |
| --- | --- |
| `packages/contracts/journeys/src/journey.ts` | `Journey`, the Effect Schema |
| `packages/contracts/journeys/src/validate-journey.ts` | `validateJourney`: the rules beyond the Schema |
| `packages/contracts/journeys/journeys/<id>.json` | one journey per file, named after its id |
| `packages/contracts/journeys/i18n/<language>.json` | the survey texts, by key |
| `packages/contracts/journeys/src/journey-catalog.ts` | imports every file once; a test fails on one left out |
| `packages/backend/admin/src/journey-sql.ts` | the one Basin query a journey needs |
| `packages/backend/admin/src/journey-funnel.ts` | the engine: steps, conversion, median times, breakdowns |
| `packages/backend/admin-ui/src/journeys/` | the admin's Journeys page and the draft page |

## The description

```json
{
  "id": "first-game",
  "version": 1,
  "title": "Onboarding → pair → first game",
  "key": "account",
  "order": "strict",
  "window": "14d",
  "steps": [
    { "id": "onboarding", "label": "Saw onboarding", "events": ["OnboardingStepViewed"],
      "where": [{ "field": "detail", "is": "age" }] },
    { "id": "paired", "label": "Pair formed", "events": ["PairClaimed"] },
    { "id": "first-game", "label": "First game", "events": ["GameStarted"], "by": "pair" }
  ],
  "breakdowns": ["app_version", "os", { "experiment": "hints" }],
  "surveys": [ … ]
}
```

- **`version`** goes up when what the journey counts or asks changes. Survey answers keep the
  version they were given in.
- **`key`** is what joins one step to the next: `account` (a person's `analytics_id`) or `pair` (the
  pair hash). `visit`, `invite` and `campaign` are the web's and come with the web events' columns;
  until then `validateJourney` refuses them rather than count nothing.
- **`order`**: `strict` counts a step at or after the step before it; `any` counts every step that
  falls inside the window, in any order. Either way a unit reaches step N only once it reached all
  the steps before it.
- **`window`**: from step 1 (`1h` to `90d`). A unit enters at its first step 1 in the chosen range
  (7, 30, 90 days or all time).
- **Steps** are names from the closed event list ([analytics.md](analytics.md)): any one of
  `events` is the step, and `where` narrows it by `detail`, `app_version`, `os` or `platform`.
  `by: "pair"` (account key only) counts an event by either partner, from the moment the person
  joined that pair: a game the partner started is the pair's first game too. `link: "separate"`
  marks a step with no honest link to the ones before it: it is counted on its own, in the same
  range and breakdown, and the page says "counted apart" and shows a ratio of counts, never a
  conversion.
- **`breakdowns`** are the cuts the page offers: a field of the entry event (`app_version`, `os`,
  `platform`) or an experiment's variant (`{ "experiment": "<key>" }`, the pair's variant from
  `pair_flags`). Up to eight groups; the smallest fold into "other".

### Surveys

A survey belongs to a journey and is asked on one of its steps or on the way out between two:

```json
{
  "id": "why-no-invite",
  "at": { "dropOff": { "after": "onboarded", "before": "paired", "within": "48h" } },
  "show": { "platforms": ["ios"], "languages": ["en", "ru"], "sample": 100, "frequency": "once",
            "cooldown": "3d", "skipAnswered": true },
  "first": "reason",
  "questions": [
    { "id": "reason", "text": "invite-partner.why.reason",
      "kind": { "_tag": "Single", "options": ["not-ready", "partner-no-iphone", "other"] },
      "next": [{ "when": { "option": "other" }, "goto": "other" }] },
    { "id": "other", "text": "invite-partner.why.other", "kind": { "_tag": "Text", "maxLength": 280 } }
  ]
}
```

- **`at`**: `{ "step": "<id>", "delay": "2h" }` after a step, or `dropOff`: `after` happened and
  `before` did not follow within `within`.
- **Questions**: `Single`, `Multi` (with `min` and `max`), `Scale` (2 to 11 points), `Nps` (0 to
  10) and `Text`. `next` branches on an option or on a score (`atLeast`, `atMost`); without a rule
  that holds, the next question in the list, and after the last, the end. A survey cannot loop.
- **Texts** are keys into `i18n/<language>.json`; an option's text is the question's key and the
  option id (`invite-partner.why.reason.other`). Every language a survey is shown in has every key.
- **`show`**: platforms, languages (all without the field), a sample in percent (a stable hash of
  the unit and the survey), `once` or `{ "every": "30d" }`, a cooldown between any two surveys to
  the same person, and whether someone who answered is asked again.

Surveys are described and checked today, and the page marks the step each is tied to. Showing them
and their answers come in the next parts: an answer is a `JourneyAnswered` event with the journey's
id and version, so the page puts it on the step or drop-off it was asked at, cut the same way. In
the app they stay behind a server flag.

## How it is counted

`GET /admin/api/journeys/<id>?range=7|30|90|all[&breakdown=<name>]` reads Basin once with
`journeyRowsSql`: the events of the journey's names in the range, each id once, at most
`perGroupCap` (200) per name, detail, person and pair, the earliest first, plus the pair claims when
a step is by the pair or a breakdown is an experiment. The engine matches steps and filters, so the
SQL holds no journey logic.

- **Timing is exact**: each event's own moment, not a day's first and last as the Overview's rows
  have. The cap can only place a step later than it was, never earlier, and the page says when a
  query reached it.
- **Median times** from the step before and from step 1, over those who reached the step.
- **Still inside the window**: how many of those who entered can still go on; their absence from a
  later step is not yet a drop-off.
- **Too few**: a count, its share and its median are left out when it or the step before rests on
  fewer than 5 units, as everywhere in the admin.

`GET /admin/api/journeys` lists the catalog and the event names. `GET
/admin/api/journey-draft?journey=<json>` counts a journey that is not in the catalog yet, after
`validateJourney`: the admin's draft page builds one from pickers and prints it as the file to add.
The agent API has the same three, and the CLI has `analytics journeys`, `journey <id>` and
`draft-journey --json "$(cat <file>)"`.

## Adding one

1. Write `packages/contracts/journeys/journeys/<id>.json` (try it first on the admin's draft page,
   or with `pnpm -s admin analytics draft-journey --json "$(cat <file>)"`).
2. Import it in `journey-catalog.ts`, and add any survey texts to every `i18n/<language>.json`.
3. `pnpm turbo run test --filter @billet/contracts-journeys` checks the Schema, `validateJourney`
   and the texts. Merge.
