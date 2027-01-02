# Design system

One look for the whole app: native iOS 26 with a warm honey accent. Everything below lives in the Swift
package `packages/ios/design` (module `Design`); `Settings → Labs → Style` draws it on a device. Read this
before writing or changing any SwiftUI under `apps/ios` or `packages/ios`.

The model behind the rules, clay for content and glass for chrome, is [design/one-system.md](design/one-system.md);
where the app stands against it is [design/audit-2026-11-11.md](design/audit-2026-11-11.md).

`docs/design.md` is the old Little House design and does not describe the app.

What the owner decided, reversed and rejected is in [design-decisions.md](design-decisions.md); read it
first. A UI change is judged on the Simulator against the owner's screenshots, not by green tests.

## Layout and motion

The package governs where things sit and how they arrive, not only their colours. Six rules, accepted by the
owner (2026-12-28 audit); a new screen is built from a template below, and a UI pull request carries before and
after shots of the screens it touches.

1. **One gutter.** `Space.gutter` (20) at the sides of every tab, sheet, page and action slot. Gaps come from the
   scale 4 / 8 / 12 / 16 / 24 / 32 by role (see [Spacing by role](#spacing-by-role)), never a step plus a number.
2. **The sheet template.** The title sits in the bar at a fixed height; chips, a subtitle line or a search field
   sit in the sheet's header slot (`header:` or `.sheetHeader`), at one height on every sheet; the content is
   pinned to the top under them; the primary action is at the bottom and the secondary is quieter. Only the empty
   state is centred.
3. **The game template.** `GameIntro`: art of a constant size at the top, one line of what to do, a big Play as the
   sheet's primary at the bottom. The length of the line never moves the art. Rules are taught by a highlighted
   first move, not a paragraph.
4. **One empty state.** `EmptyState`: a picture or an icon, one line, an action. Alone in a sheet it is centred
   between the header and the actions; inside a list it is one of its items.
5. **One entrance.** A sheet, its buttons and its chips arrive in one animation, at the height they keep; a page's
   content is ready before the push. No surface is swapped for another by an `if`/`else` with two transitions:
   one surface stays and animates its contents.
6. **Buttons by role.** One honey `PrimaryButton` per screen; the secondary is a glass or outlined capsule, or
   quiet beside a primary; close and delete are the system's. Neighbours share one size and one radius.

### Templates

| Screen | Template |
| --- | --- |
| A sheet | `BilletSheet("Title", size:) { content }`, chips in `header: { }`, actions in `primary:` / `secondary:` |
| A sheet whose content is its own scroll view (a deck, a list that pages) | `BilletSheet(scrolls: false) { ScrollView { … }.sheetHeader { chips } }` |
| A game's, a quiz's or a tier list's first page | `BilletSheet { GameIntro("One line") { art } } primary: { PrimaryButton("Play") }` |
| Nothing here, waiting, failed | `EmptyState` (or `ErrorState`) as the whole content of the sheet |
| A tab's root | `TabPage { sections }` |
| A pushed page | `Page { sections }` |
| A full screen with a main action | `Screen { content } primary: { }` |

### Spacing by role

| Role | Token | Value |
| --- | --- | --- |
| Screen gutter: tabs, sheets, pages, action slots, the shared header | `Space.gutter` (`TabMetrics.side`) | 20 |
| From the bar or header to the first section, and after the last | `Space.pageEdge` | 16 |
| Between sections (a section header and its cards make one section) | `Space.section` | 24 |
| Between the items of a section: cards in a list, a header and its first card | `Space.item` | 12 |
| Inside a card | `CardMetrics.padding` | 16 |
| A sheet's header slot: between its rows, and under it | `Space.s` | 8 |

The steps `xs`…`xl` are for gaps inside a component (an icon and its label, a title and its line). `xxs` (2)
sits only between a title and the line under it.

## Rules

1. **No raw colours or fonts in feature code.** Colours are `Ink.*` and `Color.honey`; type is the
   `.ourio*` text styles. `Color(hex:)` is for art (scenes, icons' own tints), never for UI chrome. CI fails on a
   new `Color(red:` or `.font(.system(size:` outside the package (`packages/ios/scripts/check-design.mjs`).
2. **One sheet scaffold:** `BilletSheet`. No hand-built headers, no `NavigationStack` + `toolbar` of your own for a sheet.
3. **Close and confirm have one place, drawn by the system.** `BilletSheet` puts them in the native toolbar
   (`.cancellationAction` / `.confirmationAction`), so iOS 26 draws the Liquid Glass buttons, the tinted confirm
   and the hit areas. A sheet that confirms something (edit, add, compose) has `xmark` leading and the honey
   `checkmark` trailing; an informational sheet has only `xmark`, trailing. Pushed screens get the system back
   chevron. Never "Done" or "Cancel" text, never a hand-drawn circle. With `hasChanges:` confirm stays disabled
   until something changed, closing asks "Discard changes?" and a swipe down is blocked meanwhile. A count under
   the title is `subtitle:`, in the same slot.
4. **One card, one inset.** Cards and grouped sections are `cardSurface()` at `Radius.card`
   (one flat `Ink.surface` a rung above the screen and a hairline edge, no shadow: shadows belong to what floats,
   `Toast`, sheets and glass), padded by
   `CardMetrics.padding` (`check-design.mjs` fails on a `.cardSurface()` padded by anything else on every side); screens and sheets keep `Space.gutter` (20) at the sides, 16 over the room. A card that opens
   something starts with `CardHeader`. The surface and its edge are the package's; feature code adds none of its
   own, and no shadow (`.cardShadow()` is `Toast`'s). One `warm` card per screen at most; on a screen of cards
   (Us) they all share the one surface. No blur or material on a card. A card that is itself the button has one
   action: one row of art, title and status, with a chevron, and no button of its own inside (`ModuleCard`).
5. **One shape language** (see [Shape](#shape)): corners come from `Radius`, fields from `Field`, and nothing in
   feature code writes a radius as a number. CI fails on a new one (`check-design.mjs`, `radius-baseline.json`).
6. **One primary action per screen:** `PrimaryButton`, honey, full width. Next to it `SecondaryButton`. A
   disabled button is flat (`Ink.disabledFill`, no border, no honey) and its label `Ink.disabledText` stays
   4.5:1; never fade a button yourself.
7. **Glass is for chrome that floats:** header buttons, the tab bar, the toolbar of a full-screen canvas. Never glass
   on glass, never glass behind reading text, and not on every card of a scrolling list.
8. **Spacing comes from `Space`**, sizes from `Size` (`Size.control` = 44 is the height of every header control).
   A padding or spacing written as a number, a `.buttonStyle(.plain)` (no pressed state) and a system text style
   (`.font(.title)`) are counted per file by `check-design.mjs`; the counts only go down.
9. Numbers that change get `.monospacedDigit()`; animate them with `.contentTransition(.numericText())` only
   while the value changes.
10. Text on honey is `Ink.heroInk`; white on honey is unreadable.
11. **One glass, three roles** (below): every floating surface is `glass(_:role:)` or `accentGlass()`: the
    system's regular glass, untinted, with `Ink.glassGlyph`, never white on clear glass. A tint dense enough to
    carry the glyph by itself made every control a dark slab over the room; the regular glass frosts enough on
    its own, and the glyph adapts to the theme. The coin has a dark ring so it never melts into honey.
12. **Icon tiles are `RowIcon`, in two styles.** `.clay` is the mark of a card, a tile or an empty state: a
    rounded tile filled with its tint, the glyph in the tint's deep shade. `.well` is a row's quiet mark: the
    glyph on the tint at 20%. No tint is the accent; destructive is `Ink.destructive` only. A list of rows stays
    quiet, so a screen never shows more than a few clay tiles.
13. **Switches, not tabs.** Toggles are `.toggleStyle(.switch)` with the honey tint. No segmented control in
    content. Where you are among a few places (the World's rooms, Moments' Photos | Board) is one
    `PlaceSwitch` in the header's `below` slot: one glass capsule naming the place with a chevron, and the system menu of
    them on a tap; never a segmented control, so the header holds the same capsule in every mode. The Shop's shelves are
    `GlassSegmented`, one glass bar with an icon on each that scrolls sideways inside its capsule (`symbols:`),
    the segments fading out at its ends rather than cut by its rim. Chips of their own over the page would let it show between and behind them.
14. **Scroll edges are soft.** Every scroll view fades out under bars, the header and the tab bar with
    `.ourioScrollEdges()`: the system's iOS 26 scroll edge effect, the same at the top and the bottom, as in the
    system's own sheets. `Page`, `BilletSheet`, `TabPage` and Home's bars already apply it. Content at rest starts
    below the bar, so only what has scrolled under it softens. Before iOS 26 Home's bars draw the fade themselves.
    Never a gradient or ground of your own laid under a bar: it shows as a band. The one exception is the top under
    a bar, a tab root's shared header or a sheet's title bar: `.tabScrollEdges()` (`TabPage` applies it) and
    `.scrollGround()` (`Page` and `BilletSheet` apply it) lay `TopEdgeVeil` there, blur heaviest
    at the screen's edge with a light shade of the ground, whole down to the header's bottom and gone `Space.xl`
    below it, shown only once content has scrolled under. The system's soft edge fades out above the header's lower
    half, so a line passing behind its round controls stayed readable; its hard edge is a dense band with a line. The tabs
    sit on one flat `Ink.screen`, with no glow, vignette or bokeh, and their roots (`TabPage`, the Shop) take the
    system's edge under the shared header and the tab bar. In a sheet the system draws no edge effect under its
    bar, so the package lays a **scroll ground**: `.scrollGround()` draws the screen's colour behind the bar once
    content scrolls under it, fading out over `Space.xl` below, and nothing at rest. `BilletSheet` and `Page`
    apply it. A horizontal shelf inside a page (Us's Games) runs to the screen's edges with `contentMargins` and
    stays clipped, never `scrollClipDisabled()`, which draws it past the page's soft edge. Chips, a search field or a subtitle pinned over a sheet's
    list go in the header slot (`header:`, or `.sheetHeader { }` on a sheet's own scroll view), which carries the
    same ground; `.scrollHeader { }` is the bare slot for a header that lays out its own insets. `check-design.mjs` fails on a scroll view without either in a file on the design package,
    and on `.scrollEdgeEffectStyle` or `.scrollEdgeEffectHidden` outside the design package.
15. **A horizontal drag on the scene never switches rooms.** The room is changed only by the room switch;
    drags belong to the cat, the camera and the laser.
16. **Contrast is tested.** `ContrastTests` computes the Ink pairs from `Palette` for light and dark; a new
    pair of colours gets a test there.
17. **A game, quiz or tier list is one sheet shape** (recipe 4 below). Back is the system chevron, leading in
    the bar (`.sheetBack` or a real push), never a "Back …" button in the content. The main action is pinned at
    the bottom (`BilletSheet { } primary: { } secondary: { }`); the way out beside it (skip, later) is
    `SecondaryButton(style: .quiet)`. Rare actions (a new board, start over) go in the bar's `.sheetMenu`, not
    next to the play controls. The first page is a `GameIntro`. Waiting, empty and finished states are an
    `EmptyState` with the app's own art (`EmptyState(title:text:art:)`) as the sheet's whole content, which the
    sheet centres; never a giant symbol at the top of an empty sheet, and never `Spacer`s to centre. Asking
    before something is thrown away is `.destructiveConfirmation`: the system alert, Cancel and a red verb;
    never a `confirmationDialog`, which iOS 26 draws as a popover without Cancel.
18. **Haptics have five names** (see [Haptics](#haptics)), injected, and silent when Settings turns them off.
19. **The other partner is named by `PartnerWords`.** Copy reads "Ilya's half" or "your partner's half", never
    "Partner's half": `Couple.words(for:)` gives `subject`, `sentenceStart`, `possessive` and
    `sentenceStartPossessive`. "Partner" alone is the avatar's label, not a word for a sentence.
20. **No late layout shifts.** What a screen loads after it opens never moves what is already drawn. Every card
    is there from the first frame at its final height: while its data is out it draws in `.loadingPlaceholder()`
    (the package's one redaction, no spinner that changes size), or, when it has no words of its own yet, as a
    `Placeholder` of the shape it becomes (`.rows(n, header:)`, `.lines(n)`, `.block(aspect:)`). A reload keeps
    the content it has. Text whose length changes with the data sits in a
    slot of fixed lines (`.lineLimit(n, reservesSpace: true)`, as `ModuleCard` does for its status), and images
    have a fixed frame. A card gated by the server or a flag decides before the first frame from what this phone
    last knew (`CardMemory` for a module card, the cached `RemoteFlags`), never after a round trip. A change that
    can't be avoided animates inside the card's own frame and never pushes its siblings. `UsShiftTests`
    (`OurioTests/Layout`) holds the Us tab to this.

## Which component, when

| Need | Use |
| --- | --- |
| A sheet | `BilletSheet("Title", size:, onConfirm:) { content }` |
| A sheet with a main action (a game, a quiz step, a tier list) | `BilletSheet("Title", subtitle:) { content } primary: { PrimaryButton } secondary: { SecondaryButton(style: .quiet) }` |
| Back to an earlier step inside a sheet | `.sheetBack("the case file") { send(.back) }` on the content; a `NavigationLink` push gets the chevron by itself |
| A sheet's rare actions (new board, start over) | `.sheetMenu { Button(title, systemImage:, role:) { } }`: "More", trailing in the bar beside close |
| Ask before throwing something away | `.destructiveConfirmation(title, message:, action:, isPresented:) { }`: system alert, Cancel and a red verb |
| A waiting, empty or finished state with our art | `EmptyState(title:, text:) { art } actions: { }` as the whole content of a `BilletSheet`, which centres it between the header and the actions |
| A game's first page | `GameIntro("One line of what to do") { art } detail: { }` (art `GameIntroMetrics.art` square, the line keeps two lines' room), Play in the sheet's `primary:` |
| Chips or filters that scroll sideways | `ChipRow { FilterChip … }`: rests at the gutter, slides to the screen's edges |
| The way out next to a primary (skip, later) | `SecondaryButton(title, style: .quiet)`: honey text, no capsule |
| A bar drawn over the pages, where the pages keep clear of it | `BarPlace(height:softens:)` in the safe area bar |
| A tab's root (World, Moments, Shop, Us) | `TabPage { ... }`, or `.tabContentInsets()` on its own scroll view; no title of its own, the tab bar names it. A tab's switch is in the header's `below` slot, the same size and place on every tab: the World's rooms and Photos \| Board are a `PlaceSwitch`, the Shop's shelves a `GlassSegmented` whose segments scroll inside it |
| A pushed or full screen of sections | `Page { ... }` |
| A full screen with a main action | `Screen { content } primary: { } secondary: { }`; over art or a camera `.bottomActions(primary:secondary:)`; under a fixed header `ActionSlot` |
| Rows in a settings-like list | `GroupedSection(header:footer:) { Row ... }` |
| A row | `Row(title, detail:, symbol:, tint:) { trailing }`, `ToggleRow`, `PickerRow`, `RowChevron` |
| Any other content on a card | `Card { ... }` or `.cardSurface()`; `state: .selected / .disabled` for a card that is chosen or can't be |
| A state read at a glance that a tap acts on, in a list | `StatusRow(title, state:, symbol:, tint:, emphasis:, action:) { }` in `GroupedSection(inset: StatusRow.inset)`; `note:` instead of `action:` when nothing can be done. Only a state that wants something now is `.raised` |
| A level read at a glance that a tap acts on (the cat's needs) | `GaugeTile(title, state:, hint:, value:, symbol:, tint:, emphasis:, action:) { }` in an `ItemGrid`: a ring that fills to the level round its glyph, the percentage, the state in a word, what comes next ("Hungry in about 2 h") and the care as a pill; `note:` when nothing can be done. One tint per level; only the one that wants something now is `.raised`, and only it takes the accent |
| Several levels at once round an avatar | `SegmentedRing([.init(value:tint:)])`: an arc each, clockwise from the upper leading quarter, in the order their tiles have on the sheet the avatar opens |
| A progress along a line (a level, a trait) | `MeterBar(value:tint:)` |
| A day or a history as a few marks in order | `MomentStrip([StripMoment(id:symbol:tint:title:time:)])`: a card that scrolls sideways under faded edges and opens at the latest; a list at accessibility sizes |
| What an avatar or a round control wants, while it matters | `SymbolBadge(symbol:tint:)` at its top trailing corner; nothing when nothing is wanted |
| A card with a title, a state and actions | `ContentCard(title, subtitle:, chip:) { content } actions: { }`; its buttons sit in an `ActionRow` |
| Text with one action beside it on a card (a bundle, a bonus) | `CardActions { text } trail: { action }` |
| A shelf of things to open or buy | `ItemGrid { ItemCard(name, subtitle:, tag:, open:) { art } leadingBadge: trailingBadge: footer: }`; `tag: ItemTag(title, color:)` is its kind (a rarity) as a dot and a word. A card is one column wide: a footer that could outgrow it wraps (`FlowRow`) |
| Choose one thing from a grid, then confirm | `ItemCard(…, selected:)` rings the chosen card in honey; the confirm is the sheet's `primary:`, disabled until something is chosen, never a button at the end of the list |
| One of a few looks of the same thing (a colour of a piece) | `SwatchButton(label, isOn:) { picture }` in a `FlowRow` |
| A picture clipped to the scale | `.corners(.card / .inner / .control)` |
| A recess in a card: an art slot, a thumbnail's backdrop, an inset note | `.wellSurface()`; never a fill of your own, and never a card in a card |
| A line between two rows you lay out yourself on one card | `Hairline(inset:)`; `GroupedSection` draws its own |
| Progress toward one goal, as a bar in a card | `ProgressBar(value:total:tint:)`, with an `.accessibilityLabel` |
| A round control on content (add to a list, the next picture) | `RoundButton(symbol:label:style:)`, `.honey` for the screen's one accent; over the room or a canvas it is `GlassIconButton` |
| The top of a card | `CardHeader(title, detail:, symbol:, tint:)`, or with `leading:` / `detail:` / `trailing:` views; art goes in `CardArt` |
| A text field | `Field(placeholder, text:, axis:, lines:, font:, failed:)` |
| A field that adds what is typed to a list | `AddField(placeholder, text:, label:) { add }`: the honey add button inside the capsule's trailing end, disabled while blank; Return adds too |
| A labelled field with its error or footnote | `FormField(label, placeholder:, text:, footer:, error:)` |
| A control that is not a `TextField` but sits with fields (a search bar with an icon, a picker or toggle row in an editor) | `.fieldSurface()` |
| The main action | `PrimaryButton` (or `PrimaryButtonStyle` on a custom label) |
| A quieter action | `SecondaryButton` |
| On or off (Love, Pin to wall), or one of a row of choices | `ToggleButtonStyle(isOn:tint:)` |
| A whole row that opens something | `RowButtonStyle()`: the row lights up while pressed; a card or tile takes `PressScaleStyle()` |
| Try a failed load or send again | `RetryButton` under an `EmptyState` or in a card; `RetryButton(compact: true)` in a row |
| A round control in a header | `GlassIconButton(symbol:label:badge:action:)` |
| Where you are, among a few places, in a header (the World's rooms, Photos \| Board) | `PlaceSwitch(label, places:, selection:, identifier:, badge:)`: a `GlassMenuButton` naming the place, with the system menu of them |
| Any other surface that floats | `glass(_:role:)` inside the bar's `GlassGroup`; the main action `accentGlass()` |
| A badge on glass | `glassBadge(_:)` |
| Nothing here yet | `EmptyState`, sized to its content; `EmptyState(symbol:title:text:action:perform:)` for the one thing to do about it |
| Content still loading | `.loadingPlaceholder()` on the view with stand-in or last-known words; with none, `Placeholder(.rows(n, header:))`, `.lines(n)` or `.block(aspect:)` at the size of what arrives. Never `LoadingState` or a `ProgressView` where content will be |
| A load that failed, in place of the content | `ErrorState(title, text:) { retry }`, with the one `RetryButton` |
| Chips, a subtitle line or a search field over a sheet's content | `BilletSheet { } header: { }`; on a sheet's own `ScrollView` (`BilletSheet(scrolls: false)`) `.sheetHeader { }` |
| The title of a block | `SectionHeader` |
| A tag: rarity, discount, count | `Chip(style: .tinted / .honey / .quiet)` |
| A filter or category | `FilterChip` |
| A price in coins | `PriceButton(price, was:)`; a deal's old price sits inside it |
| A small action inside a card or toast (Place, Undo) | `PillButton(title, symbol:)`, 36 pt tall with a 44 pt tap area, the price tag's height |
| Lesser actions beside accented ones (the cat's Water, Brush, Treat under her need tiles) | `PillButton(title, symbol:, style: .quiet)`: text colour on a raised capsule, no honey rim |
| An action on a panel that floats over the room (Decorate's Store, Undo) | `GlassPillButton(title, symbol:, prominent:)` on a panel drawn with `glass(_:role: .bar)`: the header's glass, no outline; `prominent` is honey glass for the panel's one main action |
| A floating panel's confirm, and its rare or heavy actions (Decorate's Done, Reset room) | `GlassConfirmButton` at the panel's title row, the honey checkmark of a sheet's toolbar; `GlassIconMenu(label:) { }` beside it holds the rest, a destructive one asking first with the system's dialog |
| A passing confirmation over the screen | `Toast { }`: card surface and padding, above the tab bar with `Space.m` to spare |
| A first-run hint on a control | `.hint(tip, arrowEdge:, target:)`: a card drawn over Home with its arrow at the target, and a ring on it |
| The same card outside TipKit | `Callout(symbol:title:message:close:)` on `.calloutBubble(pointer:)` |
| A line the cat says, beside or under her avatar | `SpeechBubble(tail:) { Text(...) }`: one fill, one rim, no shadow |
| A note's stamp and seal | `PostageStamp`, `WaxSeal`, or `.postage(stamp:seal:width:postmark:)` on the note's face |
| A screen's few big actions side by side | `ActionTiles([ActionTile(title, status:, symbol:, tint:) {}])`: equal squares while every label fits on one line, a `GroupedSection` of rows otherwise |
| A progress toward one goal, in a hero | `ProgressRing(value:tint:) { centre }` |
| Something to open on a shelf that scrolls sideways, with art | `PosterCard(title, status:, emphasis:, action:) { PosterScene(tone:framing:hero:prop:) }`, the title under the art as a card title, never over it, three fifths of the width each (`containerRelativeFrame(count: 5, span: 3)`), stacked at accessibility sizes |
| A stamp on its own | `PostageStamp(_:size:rare:postmark:pinned:)`: `.small` in a control, `.regular` in a row, `.large` alone; `pinned` in a row, `postmark` once sent |

### Do and don't

- Do give a sheet exactly one size: `.fit` for a few controls, `.medium` or `.large` for lists. A `.fit` sheet is
  as tall as its bar, header, content and actions, measured, with nothing under them.
- Do open a sheet at the height its pushed pages need: a sheet that pushes a long page (Profile → Settings) is
  `.large`. `.expandsSheet()` grows the sheet on the push and draws the page's lower rows late; it is counted by
  `check-design.mjs` (`sheet-expand`) and only for rare pages.
- Do let a sheet that opens as a list and may load into an empty or failed state (the Inbox) keep the list's
  height and centre the state in it, so nothing jumps.
- Do keep the toolbar to close or confirm.
- Don't draw an `xmark` yourself, or add a `Button("Done")`.
- Don't put `ContentUnavailableView` in a large sheet; it fills the space.
- Don't force `.colorScheme(.light)` on a card to make it pop; use `Ink.surface`.
- Don't write a radius as a number, or pick one by eye; see [Shape](#shape).
- Don't fill a shape behind content yourself (`.cornerFill`, `.background(Ink.surface…)`, `Ink.surfaceRaised`,
  `.listRowBackground`): a slab is `cardSurface()`, a recess in it `.wellSurface()`. `check-design.mjs` counts
  them (`flat-surface`), and a stroke of your own (`raw-stroke`).
- Don't draw a field with `TextField` + `.background(...)`; use `Field` or `.fieldSurface()`.
- Don't make a "Try again" `Button` of your own; `check-design.mjs` fails on one (`retry-baseline.json`).
- Don't stack chips or a field above a sheet's `ScrollView` in a `VStack`, or put them in the content; the rows
  cut hard under them and the chips sit at another height than on the other sheets. Use the header slot.
- Don't centre with `Spacer`s, and don't swap two surfaces with an `if`/`else` and two transitions.
- Don't make two sizes of header control; the avatars, the glass buttons and the coin pill are all 44 pt.
- Don't label a button with a bare symbol outside a toolbar: its tap area is the glyph. Frame the label
  `Size.control` square with `.contentShape(.rect)`, or use `GlassIconButton` (check-design fails otherwise).
- Don't write "she" or "her" about the cat in copy. The pair chooses she, he or they (`CatProfile.pronouns()`, `they`
  until chosen), so a line about the cat is a `CatPhrase` said by `pronouns.say(_:)` (`packages/ios/pet`), with all three
  wordings and a test; `check-design.mjs` fails on a string literal that names one. The choice is `PronounPicker`
  (onboarding's naming step, the cat sheet) and a `PickerRow` in Settings.
- Don't show a mood as an emoji. `MoodArt(mood:size:)` (`apps/ios/Shared/Mood`) draws its clay cat face from
  `Moods.xcassets`, and the plain face when there is no mood; the words beside it carry the label.

## How to build a screen

Feature code (`apps/ios/Nooki`, `packages/ios/features`) is assembled from the package; it never draws its own
corners, gaps, heights, shadows or type, and never places a screen's parts itself. Pick the template for the
screen, fill its slots, and let it decide where they sit: the gutter, the gaps by role, the header's height, where
the content starts, where the empty state goes and where the actions are. If a screen needs a place the templates
don't have, add it to the package with a `#Preview` and a gallery page, then use it.

**1. A sheet** (most of the app: lists, editors, the Us screens, the games):

```swift
BilletSheet("Calendar", size: .large) {
    NextUp(item: next)                         // the content, pinned to the top
    GroupedSection { rows }
} header: {
    SheetSubtitle(text: dayLine)               // a line, chips, a search field: one height on every sheet
    HStack(spacing: Space.s) { FilterChip(…); FilterChip(…) }
}
```

- The bar holds the title (with `subtitle:` for a count), close, confirm (`onConfirm:`), back (`.sheetBack`) and
  More (`.sheetMenu`). Nothing else.
- `header:` sits `Space.s` under the bar at the gutter; a row that scrolls sideways in it is a `ChipRow`. Content
  starts `Space.pageEdge` below and scrolls away under the header on the scroll ground.
- `size:` is one of `.fit` (a few controls: as tall as the bar, header, content and actions, measured), `.medium`,
  `.large` (lists, and any sheet that pushes a long page), `.mediumLarge`. `presentationDetents` is the package's.
- When the content is an `EmptyState` (or `ErrorState`) and nothing else, the sheet centres it between the header
  and the actions. Never centre anything else, and never with `Spacer`s.
- A sheet whose content is a scroll view of its own passes `scrolls: false` and puts its header on that scroll
  view with `.sheetHeader { }`.

**2. A sheet with a main action** (a game step, a quiz question, a tier list, a confirmation):

```swift
BilletSheet("Sudoku for two", subtitle: level) {
    CatLine(...)
    board
    keypad            // the play controls, in the content, never next to rare actions
} primary: {
    PrimaryButton("Continue", action: next)                 // only when there is one thing to do next
} secondary: {
    SecondaryButton("Skip this one", style: .quiet, action: skip)
}
.sheetBack("the questions") { send(.back) }                 // a step back, in the bar
.sheetMenu {
    Button("New board", systemImage: "arrow.clockwise", role: .destructive) { asking = true }
}
.destructiveConfirmation("Start a new board?", message: "\(words.sentenceStartPossessive) digits go too.",
                         action: "Start new board", isPresented: $asking) { send(.newPuzzle) }
```

- The content reads top to bottom: what is going on (the cat's line, the question, the place), then the thing to
  play with. It starts at the top even when it is short; the actions stay at the bottom.
- Text that changes in play never moves the board or a control. The cat's line is `CatLine`, which keeps
  room for three lines (five at accessibility sizes) and shrinks a longer one into it; any other line over
  controls keeps its room with `.lineLimit(n, reservesSpace: true)`, and a note that comes and goes sits
  last or keeps its place at zero opacity. Controls that come and go with a state stay and turn disabled.
  `CatLineRoomTests` checks the shelf under its shortest and longest lines.
- One primary at the bottom. A secondary is quieter: `.quiet` beside a primary; `.outlined` only when two
  choices weigh the same.
- Haptics: a pick is `.selection`, a commit (a digit, a guess, a drop) `.confirm`, a match or a reveal
  `.success`, a miss `.wrong`, a reset `.destructive` (the confirmation plays it).

**3. A game's first page** (Sudoku, A way up, Checkers, a quiz, a tier list):

```swift
BilletSheet("Checkers") {
    GameIntro("Each of you plays from your own phone.") {
        PuzzleIntroArt(state: state)
    } detail: {
        Chip("Your turn", style: .honey)
    }
} primary: {
    PrimaryButton("Play", symbol: "play.fill", action: start)
}
```

The art is `GameIntroMetrics.art` square at the same spot in every game, the line keeps two lines' room so a
shorter one moves nothing, and Play is the sheet's primary. The rules are not a paragraph here: the first move is
highlighted on the board.

**4. Nothing here, waiting, failed:**

```swift
BilletSheet("Who knows who") {
    EmptyState(symbol: "person.2.fill", title: "Pair up to play", text: "It's a game for two phones.",
               action: "Invite", perform: invite)
}
```

The mark is a fixed size, the text keeps two lines' room, and an action sits `Space.section` under it; with a
bottom action slot the action is the sheet's `primary:` instead. Loading is the same place: `EmptyState` or
`ErrorState` (with the one `RetryButton`), never a spinner at the top.

**5. A tab's root** (Moments, Shop, Us): `TabPage { sections }` under the shared header; its own scroll view takes
`.tabContentInsets()`, `.padding(.horizontal, TabMetrics.side)` and `.tabScrollEdges()`. A tab's switch is a
`PlaceSwitch` (or the shelves' `GlassSegmented`) in the header's `below` slot. No title of its own.

**6. A pushed page or a list of cards** (Settings, Us, the Shop's Today): `Page { ... }`, then

```swift
ContentCard("Weekend in Lisbon", subtitle: "Saved by both of you", chip: Chip("Plan", style: .honey)) {
    SecondaryButton("Edit", fullWidth: false, action: edit)
    PrimaryButton("Book it", fullWidth: false, action: book)
}
Card { CardActions { title } trail: { PriceButton(price, action: buy) } }
GroupedSection(header: "Notifications") { ToggleRow(...); Row(...) { RowChevron() } }
```

`Page` stacks sections `Space.section` apart at the gutter. `ActionRow` (inside `ContentCard`) puts buttons side
by side while they fit and stacks them, full width, when they don't; `CardActions` keeps one trailing action at
its own size beside text that wraps. A page pushed inside a sheet is ready when it lands: the sheet is already at
the height the page needs.

**7. A full screen with a main action** (onboarding pages, a pairing step, a paywall-like explainer):

```swift
Screen {
    SectionHeader("Name your cat")
    FormField("Name", placeholder: "Mochi", text: $name, error: nameError)
} primary: {
    PrimaryButton("Continue", action: next)
} secondary: {
    SecondaryButton("Skip for now", action: skip)
}
```

The primary is always last, `Space.s` over the safe area, at the same height on every page; the content scrolls
under it at any text size. A page whose content is art or a camera keeps its own layout and adds
`.bottomActions(primary:secondary:)` for the same slot.

**8. A grid of things** (shop shelves, a collection):

```swift
ItemGrid {
    ForEach(items) { item in
        ItemCard(item.name, subtitle: item.blurb, open: { open(item) }) {
            art(item)
        } leadingBadge: { item.rarity.chip } trailingBadge: { dealChip(item) } footer: {
            BuyButton(...)
        }
    }
}
```

Columns are equal and `Space.item` apart, every tile in a row has the row's height so the footers line up, badges
stack instead of covering each other, and at accessibility sizes the grid is one column.

**Motion.** A surface arrives once: a sheet comes up with its header, chips and actions already in it, at its
final height; nothing in it fades or slides in after. A change inside a surface animates inside it (a card's
contents cross-fade, a chip's selection slides); a surface is never replaced by another through an `if`/`else`
with a transition on each branch.

A message that floats is `Toast`; a hint is `.hint(tip, arrowEdge:, target:)`, whose card `HintLayer` draws in
Home, never as a popover; the same card elsewhere is `Callout` on `.calloutBubble(pointer:)`.

## Enforcement

- `packages/ios/scripts/check-design.mjs` (CI, `ios:format:check`) runs the rules in `design-rules.mjs` over
  feature code: raw colours, non-`.ourio` fonts, numeric paddings and heights, hand-made corners, shadows,
  flat fills, strokes, blurs and materials, `GeometryReader`, system or plain button styles, TipKit without the Hint style, and Text
  without a text style; and the composition rules: a sheet's detents, grabber or ground set outside the package
  (`sheet-presentation`), a `NavigationStack` of a hand-built sheet (`sheet-template`), `.expandsSheet()`
  (`sheet-expand`), a stack centred by a `Spacer` at each end (`spacer-centring`), two surfaces swapped by an
  `if`/`else` with a transition on each branch (`surface-swap`), and a gap off the scale such as `Space.s + 2`
  (`space-arithmetic`). Each file may keep at most its count in `packages/ios/design/lint/baseline.json`, which
  only shrinks (`node packages/ios/scripts/check-design.mjs --update` lowers it after a cleanup, never raises it).
  `lint/allow.json` exempts a path from one rule and grows only together with a change to the design package.
  Every rule has a failing and a passing fixture (`packages/ios/scripts/fixtures/design`).
- `scripts/check-ui.sh` is the pre-merge check for a UI pull request: the rules against main, their fixtures,
  swift-format. `scripts/gallery.sh` draws every component and the key screens at the SE and Pro Max sizes and
  at the largest text size and compares them with the WebP references in `packages/ios/design/Tests/Gallery`;
  `--record` takes a new drawing as the reference after a deliberate change.

## Never

- A number for a padding, a gap, a height, a corner or a font size in feature code.
- `Color(...)`, `.white`, `.black` or a system colour for UI; `.font(.system...)`, `.headline` and friends.
- `RoundedRectangle`, `.cornerRadius`, `.clipShape(.rect(cornerRadius:))`: use `Card`, `.cardSurface()`,
  `.corners(_:)`.
- `.cornerFill`, `Ink.surface` or `Ink.surfaceRaised` as a fill, `.listRowBackground`, `.stroke`, `.strokeBorder`:
  content sits on `cardSurface()` or in `.wellSurface()`.
- `.shadow`, `.blur`, a `Material`, `.glassEffect` of your own (`Toast` and `glass(_:role:)` have theirs);
  `GeometryReader` for layout.
- `.buttonStyle(.plain / .bordered / .borderedProminent)` on a visible button; a hand-made toast, hint or
  "Try again".
- A CTA anywhere but the bottom slot of `Screen` on a full screen, and two buttons squeezed into one row.

## Tokens

| Token | Use |
| --- | --- |
| `Ink.screen`, `Ink.surface`, `Ink.surfaceRaised`, `Ink.separator` | backgrounds and hairlines, adaptive |
| `Ink.cardFill`, `.honeyFace` | the card's own gradient and a honey button's lit face; feature code reaches them through `cardSurface()` and the buttons |
| `Ink.text`, `.textSecondary`, `.textTertiary`, `.accentText` | text, adaptive |
| `Ink.glassFill`, `.glassGlyph`, `.glassGlyphSecondary`, `.glassRim`, `.glassSelection` | the glass roles, adaptive |
| `Ink.disabledFill`, `.disabledText`, `.destructive` | disabled buttons, destructive text and tiles |
| `Ink.primary`, `.secondary`, `.glassTint` | white on the dark full-screen canvas's warm glass only |
| `Color.honey`, `.honeyDeep`, `.blushPink` | accent fills; blush is love and hearts only |
| `Color.lilac`, `.sage` | with honey and blush, the clay tints of the cat's four needs (Rested, Playful, Full, Loved); never a button or text |
| `.ourioLargeTitle` `.ourioTitle` `.ourioValue` `.ourioHeadline` `.ourioBody` `.ourioCallout` `.ourioCaption` `.ourioMicro` | text styles; `ourioMicro` is 12 pt, the smallest text in the app |
| `Space.xs…xl`, `Space.gutter`, `CardMetrics.padding`, `Radius.*`, `Size.*` | spacing, corners, sizes |
| `Motion.*` | every animation, see Motion |
| `Look.current` | which set of colours and display face the tokens above serve: `classic` (cream, honey, SF Rounded) or `dusk` (the landing's warm night, amber, Bricolage Grotesque). Chosen in Settings → Labs → Look, read once at launch; `Palette` holds a `Tones` per look and `ContrastTests` checks each |

Over the room use the glass roles; elsewhere solid surfaces. Nothing in the app is red for the cat or the couple.

## Glass

Every piece of glass in the app's chrome is one of these. `Tokens/Glass.swift` holds them.

| Role | Where | Glass | Tint | Rim | Shadow | Ink |
| --- | --- | --- | --- | --- | --- | --- |
| `control` | header buttons, coin pill, the pet, a sheet's close over a canvas | regular, interactive | none | 1 pt `Ink.glassRim` | the system's own | `Ink.glassGlyph` |
| `bar` | tab bar, Photos \| Board switch, a label over the scene | regular | none | 1 pt `Ink.glassRim` | the system's own | `glassGlyph`; unselected `glassGlyphSecondary`; selected on `Ink.glassSelection` |
| accent | the "+" beside the tab bar | prominent, interactive | honey | the system's own | the system's own | `Ink.heroInk` |
| badge | counts, Lv., heart and crown, the partner's mood | none, solid | honey, blush or `Ink.surface` | 1.5 pt `Ink.glassFill` | none | `Ink.heroInk` |
| lens | the tab bar's selection while a finger holds it (`glassLens`), over the bar and outside its group | clear | none | the system's own | the system's own | what shows through it |

- **One container per bar.** The header (with the World's room switch under it) is one `GlassGroup`, the tab
  bar and the "+" another. Every group blends at `GlassMetrics.blend` and every row keeps `GlassMetrics.gap`,
  so neighbours morph when they appear and never merge at rest.
- **No shadows of our own on glass.** The system casts one; another is a blur pass over a backdrop that
  changes every frame. The avatars beside the glass take the badge ring, `Ink.glassFill`, and no shadow.
- **Reduce Transparency** draws a role solid on `Ink.surface` with the same rim; the system frosts the native
  glass (sheet close and confirm, the accent) itself.
- **Sheets' close and confirm** are the system's toolbar glass (`BilletSheet`), not a role.
- **The perf arms** (`-perf.hud opaque|flat`) replace a role by an opaque or flat `Ink.surface`; they keep the
  rim, so only the glass changes.
- The two-argument `glass(_:tint:clear:interactive:)` and `warmGlass` are for art inside content and the dark
  full-screen canvas only; chrome never uses them.

## Shape

One corner scale, and corners are concentric: a shape nested in another, inset by `p`, has the outer radius minus
`p`, so the gap between them is even all round. The values live in `Metrics.swift` and `MetricsTests` holds the
relations, so a redesign changes a token, not the screens.

| Token | Value | Use |
| --- | --- | --- |
| `Radius.sheet` | `card + Space.gutter` | the system sheet's corner, which iOS draws; content at the gutter is a `card` |
| `Radius.card` | 28 | every card, grouped section, tile, panel and large picture on a screen or sheet |
| `Radius.inner` | `card − CardMetrics.padding` | what sits inside a card's padding: thumbnails, posters, peeks, small grid tiles |
| `Radius.control` | `Size.button / 2` | every text field and choice row: a one-line field is the buttons' capsule |

- Buttons, chips, pills and price tags are capsules (`PrimaryButton`, `SecondaryButton`, `Chip`, `PriceButton`).
  A `Field` has their height and, at one line, their shape; a taller one keeps the round ends.
- A card is the container shape for what is inside it, so an iOS 26 `ConcentricRectangle` there follows its
  corners. Prefer `Radius.inner` where the inset is the card padding, which is why a card's content always
  sits at `CardMetrics.padding`: art in a tile padded tighter has corners squarer than the card's.
- One card family: `Card`, `CardMetrics.padding`, `CardHeader` with a `Size.cardMark` clay icon (`RowIcon`) or
  `CardArt`, the title in `.ourioHeadline` over a `.ourioCaption` line `Space.xxs` under it, a `RowChevron` when it opens something.
  The screen's hero differs only by `warm`.
- Art (paper, pens, gift boxes, window views, widgets) may keep its own drawn corners; those files are in
  `packages/ios/scripts/radius-baseline.json` and may only shrink.

## Motion

One scale, in `Tokens/Motion.swift`: two durations, one spring and the track under a finger. Screens never pick a raw curve or time.

| Token | Value | Use |
| --- | --- | --- |
| `Motion.quick` | 0.2 s | a control's own change and a page swapped in place: the selection pill, a hover, a tab's page |
| `Motion.standard` | 0.35 s | a larger move that brings in something new: a panel, a card opening |
| `Motion.spring(_:)` | spring, bounce 0 | everything that moves; nothing overshoots |
| `Motion.track` | interactive spring, `Motion.follow` (0.12 s) | something under a finger: the tab bar's lens |
| `Motion.fade(_:)` | ease-in-out opacity | a page swapped in place, what leaves, and everything under Reduce Motion |

- **A tab switch cross-fades the page and nothing else.** The new page is whole in its first frame; the old
  screen's last frame fades out over it on `Motion.fade()`, under the header and the tab bar, which stay put
  and never animate as a whole (no `withAnimation` around `state.tab`).
- **One tab bar, over the pages.** The bar is drawn once over every tab, and the pages keep its place clear
  with `BarPlace` in the bottom safe area bar. A bar set into the safe area bar itself is built anew with
  every page, since each page's scroll view takes its bars into itself, and its pill jumps instead of
  gliding.
- **The bar is scrubbed like the system's.** A press anywhere on the bar raises a lens of clear glass
  (`glassLens`) out of the pill, under the finger, and the bar swells a little; the lens follows the finger
  1:1 on `Motion.track`, overhangs the ends a little on a rubber band, stops short of the "+", draws the
  glyphs under it selected and magnified on top of its glass (the bar's own are cut out there, since clear
  glass bends them), and on the lift settles into the pill on the nearest tab with `Motion.spring()`
  (`TabBarMachine`, `TabLens`). A light tap marks each tab the lens crosses.
- **The switch lands with the finger, and waits for a slide.** The tab under a press is shown at once: a tap
  lasts about a tenth of a second, so a switch that waited for its end would come that late after the pill.
  A slide leaves the page alone until the finger lifts, so a scrub never builds the pages it passes.
- **One pill for the bar**, moved by an offset; while the lens is up it travels hidden under it. A switch from
  elsewhere (a link, VoiceOver) moves it at once. Only the bar reads the finger's state, so a touch on it never
  runs Home's body.
- **Opacity and drawn offsets only**, never a frame, a padding or a safe area: those lay the page out again
  on every frame of the animation. Nothing is inserted or removed inside glass to animate it.
- **Keep the switch's frame light.** It already builds the new page; state written in
  `onChange(of: state.tab)` runs Home's body a second time, so write only what changes the screen.
- **Reduce Motion fades.** The selection pill fades out of one tab and into the next instead of sliding; the
  tab bar shows no lens and does not swell, its pill moves from slot to slot under the finger.
- **The room is never seen empty or filling in.** Leaving the World, its last frame fades out under the new page;
  coming back, after a sheet, a game, a switch of rooms or a launch, a picture of the room as it was stands in
  its place and fades out (`Motion.standard`) once the room has drawn whole. With no picture yet, the room fades
  in on the backdrop. One treatment, `RoomCover` at `RoomHost` ([scene-loading.md](scene-loading.md)).

## Haptics

Five names in `Tokens/Haptics.swift`; screens never pick a raw `SensoryFeedback` or a UIKit generator.

| `Haptic` | Feels like | Use |
| --- | --- | --- |
| `.selection` | selection tick | a choice moved: a tab, a chip, a cell, a card picked up or dropped, a row changed, back |
| `.confirm` | light impact | something committed: every `PrimaryButton` (built in), a digit placed, a guess, a move sent |
| `.success` | success | it worked out: solved, matched, revealed, sent |
| `.wrong` | warning | not that: a wrong guess, a refused move, a failed send; gentler than `.error` |
| `.destructive` | heavy impact | something thrown away; `.destructiveConfirmation` plays it |

- Declarative: `.haptic(.selection, trigger: value)`, or `.haptic(trigger: value) { old, new in ... }` returning
  a `Haptic?`.
- Imperative, for a moment that is no state a view watches (a scene event, a timer): `@Environment(\.haptics)
  var haptics` and `haptics.play(.success)`. A store or a scene takes a `Haptics` in `init`.
- The app injects one `Haptics` (`.environment(\.haptics, ...)` in `OurioApp`) that reads the Settings switch
  at every play. Nothing else reads `UserDefaults` for it, and `.sensoryFeedback` outside the package skips
  the switch.
- Two feels are tuned past the five and keep their own impacts, gated on `haptics.isEnabled`: the room's
  games (`GameDeck`: a brush stroke is softer than a tap) and the hide-and-seek hunt (warmer is felt harder).

## Previews

Every file of the package has a `#Preview` drawn in light and dark (`BothSchemes`). Pick an iPhone in the
Canvas. A sheet's preview draws its content inline, because the Canvas cannot show a presented sheet. The
`Catalog` preview shows the Ink colours, the type ramp, Space and Radius and every component on one screen, and
the header over a room-like backdrop.
