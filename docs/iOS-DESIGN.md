# Tidbits Trivia — iOS / iPadOS Design (BINDING)

**Binding.** Every new view, tab, sheet, grid, card, route, or toolbar
item in the iPhone/iPad app must trace to a rule in this document. When
something feels overwhelming, squished, or inconsistent, **fix this
document first, then fix the feature.** Proposals (and commits) cite the
rule they implement, e.g. "per iOS-DESIGN §5.3."

Division of labor:
- **This doc** = the binding contract for the iOS/iPadOS surface:
  navigation shell, touch idioms, Home + Records composition, the
  chunky-card system, game-play presentation, state.
- **`docs/tvOS-DESIGN.md` / `WEB-DESIGN.md` / `ANDROID-DESIGN.md` /
  `macOS-DESIGN.md`** = the sibling contracts. The platforms share
  *verbs*, never *idioms* (PARITY "same verb, native idiom"). When a
  rule below deliberately inverts a sibling rule (e.g. §4.1 vs
  tvOS §6.1), that inversion is load-bearing — do not "harmonize" it.
- **`ios-production-gotchas` skill** = the mechanics + failure modes
  this doc does not restate (presentation races, fill-image blowups,
  dark-mode accent trap, size-class adaptivity, simulator verification).
- **`PARITY.md`** = what ships where; updated in the SAME change set.
- **`DECISIONS.md`** = the why behind non-obvious rules.

All iOS UI lives in `TidbitsTrivia/iOS/*.swift` behind `#if os(iOS)`.
Shared logic (models, `AppStore`, the game engine, `RecordsStore`, the
corpus, sync) is consumed from `Core/` verbatim — never duplicated. The
design system itself lives in `Core/Design/Design.swift` and is shared
with every Apple platform.

---

## §1 — Principles (the why)

1.1 **Same verb, native idiom.** The feature set matches the other
platforms; the expression is whatever iOS users already know — tab bar,
sheets with detents, `Menu`, swipe actions, `ShareLink`,
`ContentUnavailableView`. Never invent a custom control where a native
one exists (`native-platform-first`).

1.2 **Touch replaces focus. Density comes from removing chrome.** The
tap is the verb; the card is the chrome. Every divider, badge, tint, and
shadow you remove makes the remaining information read denser
(`mobile-first-density-design`). Design for iPhone portrait first, then
let iPad adapt (§2.2).

1.3 **Learning first.** Every surface should open at least one door to
curiosity, not just report a number. Records exists to let a player
*compete against their past self and revisit what they missed* — not to
tally luggage (CLAUDE.md "Why we build"; `learning-orientation-design`).

1.4 **Lean-in companion.** iOS is where a player customizes, digs into
their history, creates a quiz, and hosts/joins a Trivia Night. The
10-foot lean-back idioms (an ambient wall, an idle attract screen) do
not belong here — that is tvOS.

1.5 **Depth ≤ 2 from any tab root.** Tab → list/detail → drill-in. A
would-be third push must be a **sheet** (the drill-ins in §5) or a
scope, never a third `NavigationLink`. Game play and Settings present
modally and don't count as pushes.

1.6 **One shared data plane.** The phone consumes the same corpus,
editorial config, and CloudKit sync island as every other client. No
iOS-only reads or re-derived flags (`shared-data-plane-contract`).

---

## §2 — Navigation shell (binding)

2.1 **Three content tabs, hard set: Play · Records · Create**
(`ContentView_iOS.swift:12`). The tab bar is reserved for content verbs.
**Settings is NOT a tab** — it lives behind the gear in Home's nav bar
and presents as a `.sheet` (`HomeView.swift:53`, `:97`). Adding a tab
requires amending this rule first.

2.2 **One shell, every form factor.** Root is `TabView(selection:)` with
three `Tab`s, one `NavigationStack` per tab, in the **plain tab-bar style at
every width** — iPhone, iPad and both iPhone Duo displays. `.sidebarAdaptable`
is deliberately NOT adopted (amended 2026-12-12, §13.11): with three verbs a
sidebar lists the same three items the tab bar does while taking ~320pt from a
951pt display, and switching shells on a fold is exactly what dismissed an
open cover in Bsky Dreams. Views adapt via
`@Environment(\.horizontalSizeClass)` and measured width, **never `UIDevice`
checks** (the one exception is the orientation mask, §13.10, which is not
layout).

2.2a **Content gets a readable column on regular width.** iPhone-first
padding (`Tidbits.Metric.pad`) is correct at 390pt and wrong at 1032pt:
on an iPad Pro it stretches option buttons the full width of the screen
with the answer text stranded at the far left, and leaves two-thirds of
the display empty. Every scrolling surface caps its content with
`.readableColumn()` (760pt, centred) so a tap target stays a
sensible size and a line of text stays a readable measure. This is the
iPad twin of the macOS window-width rule — a stretched phone layout is
the anti-pattern, not a free adaptation. A screen with two kinds of content
may instead go to two columns (§13.4), capped at 1040pt; a screen that is one
form or one decision caps at 520pt (§13.6).

2.3 **One `NavigationPath` per tab, owned by `AppStore`**
(`store.playPath` / `recordsPath` / `createPath`). Views never construct
a `NavigationLink(destination:)` to a shared screen; they append to the
active tab's path. A new pushable destination is a `Hashable` route
registered once — never a per-view `navigationDestination`.

2.4 **Deep links and intents land in an inbox.** `onOpenURL` /
GameCenter challenges drop a request that the root drains once
foregrounded (`ContentView_iOS.swift:30`,
`store.drainInbox`). External entry points never mutate the tab
selection directly from outside the view tree.

2.5 **Game play and modes are full-screen covers launched from Home,
not tabs or pushes.** A round takes over via `fullScreenCover(item:)`
(§6). This deliberately inverts tvOS-DESIGN §9 (a mode *replaces the
shell*): on the phone the cover's own close affordance is the exit.

---

## §3 — Surface taxonomy (the only allowed shapes)

Every iOS screen maps to exactly one. A new shape needs a new rule.

3.1 **Tab** — one of the §2.1 verbs. `NavigationStack` + the store path.
3.2 **Card list** — a vertical `VStack`/`ScrollView` of chunky cards
(Home, Records). The canonical Tidbits surface (§7).
3.3 **Grid** — `LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))])`
for mode/category/preset pickers. The 150pt floor keeps every mode and
category name on ONE line (`HomeView.swift:336` — the owner's
"text is bad" wrap bug).
3.4 **Sheet** — transient pickers, forms, and every Records **drill-in**
(§5.4); `presentationDetents` where partial-height helps.
3.5 **Full-screen cover** — game play, and the multiplayer/night
containers, and ONLY those (§6).
3.6 **Card** — the chunky sticker card (§7) for content;
capsule chips for pickers (`ModeChip`, category capsules).

---

## §4 — Touch idiom (binding)

4.1 **`.buttonStyle(.plain)` on cards is CORRECT on iOS.** Every tappable
card wraps `Button { … } label: { card }.buttonStyle(.plain)`. This is
the exact inverse of the tvOS guardrail (tvOS-DESIGN §6.1, where `.plain`
destroys focusability) — there is no focus engine to protect, and
`.plain` keeps the card's fill from being tinted as a system button.
**Never apply the tvOS rule to iOS files or vice versa.**

4.2 **Native controls only.** Empty/error = `ContentUnavailableView`
(`RecordsView.swift:50`). Forms = `Form`/`Section`. Sharing =
`ShareLink`. Facets/sort = a toolbar `Menu`. Every list/grid/sheet
declares loading · loaded · empty · error (`universal-feature-states`).

4.3 **Pickers and drill-ins open as sheets.** The Customize sheet, the
Daily archive, and the three Records drill-ins (Recap / Domain / Best
attempts) are all `.sheet(item:)` bound to an **item, not a Bool**, so
data-dependent content never races (`ios-production-gotchas`).

4.4 **Never a fill-mode image inside `frame(maxWidth: .infinity)`.**
Category art and any hero fill via `.background`/`.overlay` + `.clipped`,
never `scaledToFill` in a flexible frame (the intermittent
layout-blowup; `ios-production-gotchas`).

---

## §5 — Home & Records composition (binding)

### Home (rule R-HOME-1, Decision 036)

5.1 **Home is ONE primary action.** The fixed order is: header →
**Quick Play hero** (the single primary CTA) → the two quiet secondary
actions (Surprise / Customize) → **Join a game card (R-JOIN-1)** → Daily
card → Trivia Night card → "More ways to play" tiles (`HomeView.swift`). Inserting a section means
amending this rule, not appending. Mode and category pickers live behind
the Customize sheet, never on Home.

5.2 **The hero is exactly one `Button`** (R-HOME-1a) — no embedded
second tap target. Surprise + Customize are two equal-weight secondary
buttons beneath it.

### Join is the second thing on Home (rule R-JOIN-1, 2026-09-06)

5.1b **"JOIN A GAME" is a full-width teal card directly under the
Surprise/Customize pair, on every platform.** A player in a room with a
code on the wall must find it at a glance, without scrolling and without
opening anything. It is never a text link at the foot of Home, never a row
inside a Trivia Night sheet, and never behind a word that does not say
"join". The card says both ways in — type the code, or scan the QR on the
big screen — and opens the unified join screen. (Owner, 2026-09-06: *"It
needs to be incredibly easy to find the Join button and not have it hidden
away either at the bottom of the screen or within another button that
doesn't intuitively mean join."*) The Trivia Night sheet may keep its
join row as a second door; the card is the first.

5.1c **A `…/live/{code}` link opens the join screen with the code filled
in** (DEEP_LINKS.md). The player scanned; they do not type.

### The joker is the table's one decision (rule R-JOIN-2, 2026-09-10)

A2.14 on the phone. While the host's pub carries `jokerRounds`, the question
card shows a "YOUR JOKER" panel with a menu of the rounds still ahead; picking
one writes `jokers/{uid}` and the label reads "YOUR JOKER · ROUND 3". Once that
round has started the panel turns into a quiet dashed note ("Played on Round 3
— every point there counts double") and cannot move. The pick is read back on
join so a reload keeps it. No panel at all when the event has no joker or no
round is left — silence, not a disabled control. Same on every joiner (web,
Android, Windows, Mac, tvOS names the round).

### Tidbits Club has exactly one door (rule R-CLUB-1, 2026-07-29)

5.2a **The app shows AT MOST ONE Club entry point, and it lives on
Home.** One quiet `Tidbits Club` row beneath the free surfaces. Every
Club feature — Link Wall, Weak-Spot Arena, Marathon, Expeditions, Story
Archive, Knowledge Atlas — is reached **from inside** that door, never
from Home, Records, or anywhere else directly.

*Why:* four Club cards on Home plus three Club "see all" rows in Records
made a mostly-free app read as a mostly-paywalled one, and made every
screen feel like a sales pitch (owner directive, 2026-07-29: *"the whole
point of Tidbits Trivia is that we are the world's best trivia app with
the least amount behind a paywall"*). The count of visible locks — not
the actual free/paid ratio — is what a player perceives as the size of
the paywall. Seven locks read as a freemium funnel; one reads as an
optional extra. This rule also protects the learning charter: a player
who opens Tidbits should meet the game, not an offer.

5.2b **The door's destination is entitlement-dependent, and it is the
ONLY place a Club offer may appear.** Members get `ClubHubView` (the
six features, each with its live state). Non-members get
`ClubPaywallView` unchanged. No other surface may present the paywall,
show a "Club" badge, or gate a tap behind an upsell — if a feature needs
a lock icon somewhere else, the bug is that the feature is in the wrong
place.

5.2c **Records is free-tier only** (amends R-REC-1 §5.4). Story
Archive, Knowledge Atlas and Marathon History move into the Club hub.
Records keeps the streak card, lifetime stats, recent games, Your
knowledge, calibration, personal bests and facts to review — all free,
all unlocked, no chevron that leads to an offer.

### Records — a dashboard, not a ledger (rule R-REC-1)

5.3 **Records summarizes; it never dumps.** Records is
"compete against your past self," and its job is to let a player **dig
in without being overloaded** (owner directive, 2026-07-03). The tab
shows an at-a-glance summary and **drills into detail via sheets** (§5.4)
— it must never render a full history inline.

The fixed order is: **streak card → lifetime stat row → recent games
(bounded) → Your knowledge (per-domain) → calibration (if any) →
personal bests → facts to review (bounded)**.

5.4 **Progressive disclosure is the core Records rule** (density §5).
Each long list shows a **bounded preview + one "See all" affordance**
that opens the full set in a sheet:

- **Recent games**: show the **3 most recent** as history cards, then a
  "See all N games ›" row opening a full-history sheet. Never
  `records.prefix(40)` inline — that inline dump is the "kitchen sink"
  bug this rule exists to prevent.
- **Personal bests**: one row per mode actually *played* (never per
  `GameMode.allCases`); each opens the Best-attempts sheet.
- **Your knowledge**: the 7 domains are bounded and are the learning
  surface (§1.3) — shown in full; each row drills into a Domain sheet.
- **Facts to review**: cap the inline preview (≤8) with the rest woven
  back into games, not listed.

5.5 **Drill-ins are sheets, never pushes** (§1.5). `GameRecapSheet`,
`DomainDrillSheet`, `BestAttemptsSheet` (`RecordsView.swift:321+`). The
full-history "See all" is likewise a sheet. A row that opens detail
carries a chevron; a row that does nothing carries none (predictable
disclosure, density §5).

5.6 **The full-history sheet is a light list, not a wall of cards.** The
summary uses chunky cards (they earn their weight at 3-5 items); the
"See all" ledger uses a lighter row (divider separation, no per-row hard
shadow) because a scannable list of 40 is not a set of hero cards
(density §1 — repeated identical shadowed boxes tile like luggage).

---

## §6 — Game play (the "player" surface, binding)

6.1 **A round is a `fullScreenCover(item:)`** launched from Home
(`GameContainerView`), applying `.ignoresSafeArea()`. Bind to the
launch *item*, never a Bool — a Bool-gated cover races to a blank first
question (`ios-production-gotchas`).

6.2 **One game engine.** Every mode (all 17 `GameMode` cases) runs the
same `GameEngine` loop; only the win condition, per-question clock, and
scoring shell differ (`GameMode.swift`). A new mode is a new case +
question shape, never a second engine. Multiplayer (Versus, Quick Match,
Trivia Night) reuses the same loop behind its own container.

6.3 **Each question shape has ONE canonical render** shared across
modes — the MCQ card, the stake confidence chips, the closest-call
slider, the ordering/matching boards, the type-answer field. Adding a
shape means adding a render + a `GameMode` case together.

---

## §7 — The chunky card system (binding)

The signature surface is the 90s-Memphis "sticker" card: a thick ink
border + a hard offset shadow (`Design.swift:101` `ChunkyCard`). It is
the one sanctioned custom surface — encapsulated in a single modifier,
not scattered styling.

7.1 **`chunkyCard()` reserves its own BOTTOM shadow gutter.** The
modifier draws a 5pt hard shadow offset by `(+shadowOffset,
+shadowOffset)` and now reserves the **bottom** space that shadow needs,
so vertically-stacked cards never collide (the "claustrophobic /
squished" bug, 2026-07-03). Call sites must NOT hand-add
`.padding(.bottom, shadowOffset)` — it doubles the gutter. The
**trailing** gutter is still reserved per call site
(`.padding(.trailing, Tidbits.Metric.shadowOffset)`) because folding it
into the modifier would misalign horizontal card grids (stat rows, tile
pairs); folding trailing in safely is the remaining ratchet
(a call-site audit + a grid-aware parameter), not yet done.

7.2 **Row cards use `Metric.rowPad` (14); feature cards use 18–20.** The
Home hero/Daily/Night cards breathe at 18–20pt internal padding; list
row cards (history, progress, bests, review) use a single shared row
padding token, never a bare `12`. Content must never butt against the
border.

7.3 **One canonical cell per list** (small multiples, density §3). Every
history row is `GameHistoryRow`; every domain row is `topicRow`; every
answer line is `AnswerRow`. A variant folds back into the canonical cell
with a parameter, never a bespoke second layout.

7.4 **A text chip declares HORIZONTAL padding, not just vertical.**
`.frame(maxWidth: .infinity)` sets the box; it does not inset the text,
so without `.padding(.horizontal, …)` a long string fills the chip and
touches the border on both sides. This is §7.2 applied to grid chips
rather than row cards, and it was violated in the Match Up value grid on
iOS AND macOS: the chips carried `.padding(.vertical, 12)` alone.

Measured with the shipped font (`NSFont.systemFont(ofSize: 15, weight:
.bold)`) against the real 181pt chip on iPhone 17 Pro, **61 of the
corpus's 2,042 Match Up values rendered edge to edge** — "Eastern
Caribbean dollar" at 180.8pt in a 181pt chip has 0.2pt to spare, and
"Corneliu Zelea Codreanu" at 180.4pt was the one caught on screen. Just
enough to fit on one line is exactly the case that looks broken: a value
too long to fit (205.9pt "Charles XIV John of Sweden") wraps and looks
fine, so the defect hides in the values that *barely* fit.

Horizontal padding is also what makes the wrap happen — it is a
correctness fix, not a cosmetic one.

---

## §8 — Typography & density (binding)

8.1 **Six levels, from `Tidbits.TypeRamp` only** (`Design.swift:44`):
L1 largeTitle · L2 section · L3 emphasized body · L4 body · L5 caption ·
L6 tabular. On iOS each level IS a system text style (§14.1), so it follows
Dynamic Type. A size outside the ramp is a violation unless it is a
deliberate display number (a hero score, the "TIDBITS" wordmark), and even
then it is `.scaledFont(size, …)`, never a raw `font(.system(size:))`
(§14.2) — refactor anything else to a ramp level. **Refuse a seventh
level** (CLAUDE.md density rule).

8.2 **Section headers are L2; captions/blurbs are L5.** One header
pattern everywhere: an L2 title, optional L5 subtitle beneath it (the
Records and Customize sections already follow this).

---

## §9 — Color & materials (binding)

9.1 **The palette is fixed to `Tidbits.Palette`** — a warm cream paper
`bg`, ink text, and the SIX "pops" (coral, blue, yellow, mint, grape,
pink; teal reserved for sweep/mix). The app never invents a seventh hue
(`Design.swift:15`).

9.2 **Brand vs semantic split is absolute.** `coral` = primary CTA;
`blue` = interactive/links; `mint`/`coral` = correct/wrong *content*
meaning. A category's color carries *content* meaning only (which domain)
— never a brand CTA color. Never repurpose correct-green as chrome.

9.3 **Legibility is centralized, in a `Pop` enum** (Decision 064, replacing
the old `legibleForeground`/`legibleAccent`, which compared colours for
equality and could fall through silently). Text/icons ON a pop use
`pop.on` (ink on coral, yellow, mint, pink, teal; white on blue and grape);
a hero title on a pop uses `pop.onTitle` (white stays on coral and grape,
D4); a pop used as TEXT uses `pop.text` / `Palette.coralText` etc. Models
expose `.pop` (`TriviaCategory`, `GameMode`, `Player`, `LinkWallPalette.pop(for:)`).
Never hand-pick a foreground per call site, and never write `.white` or a
hex outside `Design.swift` (the dark-on-dark class of bug;
`legibility-check-compositing` memory).

9.4 **Dark mode is Direction A, "Die-cut"** (docs/DARK-MODE-DESIGN.md, binding).
Every neutral in `Tidbits.Palette` is a light/dark pair: warm charcoal page
`bg #2A2521`, surfaces lighter as they rise (`bgDeep < bg < surface <
surfaceRaised`), cream die-cut `border`, a `shadow` slab that stays near-black.
Pop fills never change. Ink on an ink fill uses `onInk`. Settings >
Appearance (System / Light / Dark, default System) is stored under
`tidbits.appearance`; `-tidbits.appearance dark` forces it from a launch
argument. There is no plist pin and no `.preferredColorScheme` on iOS; the
window's `overrideUserInterfaceStyle` is set from the setting (going back
to `nil` does not reliably release a SwiftUI override).

9.5 **A light pop card is a light island.** `chunkyCard(fill:)` measures its
fill: an opaque fill brighter than relative luminance 0.2 (coral, yellow,
mint, pink, teal) resolves its CONTENT in light tokens, so `Palette.ink` inside
a Daily (yellow) card stays ink in dark mode. A pop drawn some other way (a
`Capsule().fill(pop)`) must use `pop.on` explicitly.

9.6 **Always-light artefacts.** The QR plate is `Palette.qrPlate` (white) in
every mode; print and share renders set `.environment(\.colorScheme, .light)`.
Native grouped Forms/Lists use `.tidbitsGroupedBackground()` + rows
`.listRowBackground(Palette.groupedRow)`: unchanged system greys in light,
warm charcoal in dark. Sign in with Apple uses `.appearanceAppleButtonStyle()`
(black in light, white in dark).

9.7 **A sheet has a ground.** A sheet that is not a grouped form sits on the
paper, `.presentationBackground(Tidbits.Palette.bg)`, never on the system's
glass, and a light list in a sheet clears its rows so the paper shows
(picture audit, 2026-12-31: Trivia Night and Multiplayer read as gray fog
over the page behind them).

---

## §10 — State, persistence & sync (binding)

10.1 **One read path.** Views read from `AppStore` / `@Query`; nothing
touches SwiftData or URLSession directly. Records queries are `@Query`
over `GameRecord` / `DailyStreak` / `MissedFact` / `CalibrationTally`
(`RecordsView.swift:10`).

10.2 **SwiftData models are shared with the other Apple platforms
verbatim**, in the App Group container, `cloudKitDatabase: .none` with
MANUAL sync on the same CloudKit container. Sign-in is optional and gates
ONLY sync (`per-ecosystem-sync-islands`).

10.3 **No new state without a home** — every persisted value maps to a
model here and, if synced, the sync island.

---

## §11 — Anti-patterns (never)

11.1 A fourth content tab, or Settings as a tab (§2.1). 11.2 A per-view
`navigationDestination` for a shared route (§2.3). 11.3 An inline dump of
a long list on Records instead of preview + "See all" (§5.4) — the
kitchen-sink bug. 11.4 Hand-adding `.padding(.bottom, shadowOffset)` at a
call site — the modifier already reserves the bottom gutter, so this
doubles it (§7.1). 11.5 A row card padded below `Metric.rowPad` (§7.2).
11.6 `fullScreenCover(isPresented:)` around data-dependent game content
(§6.1). 11.7 A second game engine (§6.2). 11.8 A raw `font(.system(size:))`
outside a display number (§8.1). 11.9 A brand color for content meaning
or a category color as chrome (§9.2). 11.10 A `.buttonStyle(.plain)`
rule ported from/into tvOS (§4.1). 11.11 A grid/list/sheet without all
four states (§4.2). 11.12 A size-class branch (`if regular { A } else { B }`,
or a conditional modifier) around anything that holds state — a fold rebuilds
it (§13.3). 11.13 An untitled icon toolbar item (§13.8). 11.14 A custom bar or
rail for the Duo's strip (§13.11). 11.15 A form held apart by Spacers, or a
fixed `containerRelativeFrame` height on scrolling content (§13.6).
11.16 A raw `font(.system(size:))` in iOS UI, or a fixed `frame(width:/height:)`
around text (§14.2, §14.4). 11.17 `lineLimit(1)` on content text at the
accessibility sizes (§14.4). 11.18 An icon-only control without an
accessibility label, or a tap target under 44pt (§14.6). 11.19 A movement
animation that ignores Reduce Motion (§14.7).

---

### Phone host remote (G6, 2026-09-10)

R-REMOTE-1 **The remote is reachable from the join screen** ("Hosting? Drive the
night from this phone") — the host is already standing in the room with the
join code on the projector; a separate host tab would hide the one verb they
need. R-REMOTE-2 **The room code never authorises**: pairing needs the six-digit
PIN the laptop shows, the pair screen says so, and an unpaired host accepts
nothing. R-REMOTE-3 **Four verbs, thumb-sized** — Reveal, Next, Skip, Scores —
with the current prompt above them so the host reads the question off the
phone, not the projector behind them. Mirror of the web remote (`js/live.js`).

## §12 — The tests (run before any surface ships)

12.1 **Competent-designer test** — rebuildable from one paragraph? If
no, strip decoration.
12.2 **Verb test** — what verb does this own? Colliding with a tab's
verb? Structural bug; resolve first.
12.3 **Overload test (Records-specific)** — would a heavy player (100+
games) scroll past more than ~2 screens before every remaining detail is
behind a "See all"? If yes, it violates §5.4.
12.4 **Depth test** — >2 pushes → sheet/scope (§1.5).
12.5 **Parity discipline** — `PARITY.md` updated in the SAME change set;
the proposal quotes this doc's rule numbers. A feature that lands
differently from a sibling must be the native idiom of the same verb —
name the sibling rule it mirrors or inverts.

---

## §13 — iPhone Duo and regular width (binding, 2026-12-12)

Owner, 2026-12-12: *"make sure that we have updated it for ... especially for
iPhone Duo Support ... do all of the updates based upon my other Duo optimized
apps (Bsky Dreams, Archive Watch, Centmemo, and Ear Drama)."* These rules are
the siblings' device-verified lessons (Bsky Dreams iOS-DESIGN §10, Archive
Watch §2.8 and `docs/research/IPHONE-DUO.md`, Ear Drama §3.6, CentMemo §L)
applied to a trivia game. **Apple's model: iPhone Duo is an iPhone with two
size classes, not a third app.** The closed (outer) display is compact width,
wider and shorter than any other iPhone (466 x 678pt), with the status bar,
toolbar items and tab bar in a strip down the trailing edge. The open (inner)
display is regular width in every pose: 951 x 669pt in landscape with an ~84pt
strip on the trailing edge, 669 x 951 in portrait with ordinary horizontal
bars. Every rule here applies at regular width ANYWHERE (an iPad, a Split View
pane); nothing reads the device.

13.1 **Layout keys on the size class and the measured width, never the device,
idiom, pose or orientation.** Two columns need `horizontalSizeClass ==
.regular` AND at least 700pt measured (`ReadableWidth.twoColumnFloor`); the
open Duo in portrait (669pt) therefore stays one column, and in landscape
(867pt beside the strip, up to 951pt as the strip collapses on a scroll) goes
to two. Surfaces that pair a question with its answers also need the window to
be wider than tall (§13.5): measured shape, not orientation (Bsky §10.13). No
`UIScreen.main`; measure with `onGeometryChange`.

13.2 **One page margin, from the safe area: 16pt on a phone, 24pt at regular
width** (`pagePadding()`, Ear Drama §3.6a). The strip arrives as a trailing
safe-area inset; content stays inside it and every interactive element with
it. The margin is a value change, never a new view, when the Duo folds.

13.3 **Folding and unfolding never loses anything.** A fold is a size-class
change, so it must not rebuild a view that holds state: a game in progress
(state in `store.game`; its cover is owned by Home, which survives because the
shell never changes, §2.2), a typed answer (Type-it, Name-it, a Live text,
number or ordering answer), the scroll place, and any open cover or sheet.
How: a screen that changes arrangement uses ONE layout type in every window
(`ColumnsLayout`, children tagged `.secondColumn()`), never
`if regular { HStack } else { VStack }` and never a conditional modifier
(`if wide { content.x() } else { content }` rebuilds the subtree — the Live
joiner's old `centeredInScroll` would have dropped a typed Live answer on a
fold). Never wrap a `Menu`, `Picker` or text field in `ViewThatFits` (Archive
Watch: the strip moving between 867 and 951pt flipped it and closed an open
menu).

13.4 **Which screens go two columns, and why.** Only where a screen holds two
kinds of content and the second column earns its place on the first screen:
- **Home** — the R-HOME-1 run (hero, Surprise/Customize, Join) on the left; the
  daily habit and the other ways in (Daily, Trivia Night, More ways, Club) on
  the right. The wordmark spans both; Join stays directly under the pair
  (R-JOIN-1).
- **Records** — how you have played (streak, lifetime, recent games, bests) on
  the left; what you know (Your knowledge, badges, calibration, facts to
  review) on the right. Still a summary that drills into sheets (R-REC-1).
- **Results** — the score, stats and Play Again / Done on the left; "Tidbits to
  remember" and "Tough ones you nailed" beside them. On a phone the learning
  sits between the score and the buttons; side by side, the facts are read
  beside the score that made them and nobody scrolls past them to leave
  (§1.3). With nothing to remember it stays one column.
- **The host's playing screen** — the question on the left; Lock / Reveal /
  Next and the standings beside it.
- **The game and the Live joiner** — §13.5.

Declaration order is always the one-column (phone) order, so a phone reads
exactly as before. Every other full-screen surface (Versus, Party, Marathon,
Expedition-stage and Night results; lobbies; the Link Wall) keeps one readable
column (§2.2a), and a form or a single decision caps at 520pt (§13.6). Create
stays one column: the topic field is the screen. Sheets need no rule: at
regular width they are form sheets about a phone's width already.

13.5 **The question beside its answers in a wide, short window.** At 951 x 669,
stacked, a picture round put the answers below the first screen. When the
window is regular width, ≥700pt and wider than tall, the game (`GamePlayView`)
and the Live joiner (`LiveJoinView`) put the stimulus (round banner, picture or
clip, the question) in the first column and the response (stake, the answers or
answer panel, the reveal, the standings) in the second; the Next / host bar
sits under the answer column at the same margins. **Partly folded, the split
lands on the fold**: the layout reads Apple's
`GeometryProxy.reservedRegions(kind: .division)` (iOS 27.1, behind
`#available`) and, when a top-to-bottom fold crosses the middle 30–70% of the
columns, ends the first column at the fold's leading edge and starts the second
at its trailing edge (Bsky Dreams measured the band at 455.5–495.5pt on the
device). Flat, the region is inactive and the columns split evenly around a
20pt gutter. A tall window (the Duo in portrait, an iPad upright) reads top to
bottom.

13.6 **A short window keeps the decision on the first screen.** The closed Duo
is shorter than any other iPhone, and the open Duo in landscape is 669pt tall.
- The game's picture gives up height first (220pt on a full-height phone, down
  to 120pt) so the answers stay on screen; beside the answers it grows to at
  most 360pt.
- A form (Live join, the host remote's pairing) scrolls and is centred with a
  minimum height (`centredInScroll`), never a column held apart by Spacers
  (the keyboard pushes the fields off screen) and never a fixed
  `containerRelativeFrame` height (it clipped whatever did not fit).
- A screen that is one form or one decision (a round intro, a Pass & Play
  hand-off, onboarding, Quick Match's sign-in, the remote) caps at 520pt
  (`ReadableWidth.control`): an 800pt button reads as a banner (Ear Drama
  §3.6d).

13.7 **A custom bar clears the display's corner.** The game HUD is content (the
scoreboard and clock), not navigation, so it stays ours (§13.13). With no
status bar above it (the open Duo in landscape puts it in the strip) its quit
button would sit inside the rounded corner, so the HUD takes 14pt from the top
when the top safe-area inset is under 12pt. A phone, with its status bar, is
unchanged.

13.8 **Toolbar items are titled.** Every icon toolbar item is
`Button(title, systemImage:)`: the strip shows the symbol, the overflow menu
needs the title, and an untitled image cannot move (Archive Watch §2.8).
Text-only items (Done, Cancel, Save preset) are fine; they stay in a horizontal
bar, which a sheet keeps anyway. Home's Settings gear and the Link Wall's
Close are the icon items.

13.9 **A confirmation hangs on the control that asked.** At regular width a
`confirmationDialog` is a popover pointing at the view it is attached to, so it
is attached to its button (Settings' Reset and Delete Account; a saved quiz's
row), never to a Form or a screen (Ear Drama §3.6c). When the control that
asked is gone (the Marathon resume choice, asked from the Club hub after it
closes) it is an `alert`.

13.10 **Orientations: declared for the Duo, kept portrait on a phone.** The
Info.plist (via project.yml) declares portrait AND both landscapes for iPhone,
as all four sibling apps do, so the open Duo's inner display, which follows the
hinge rather than the app's mask, lays the app out edge to edge in every pose.
At runtime `PushManager.application(_:supportedInterfaceOrientationsFor:)`
returns portrait on iPhone and everything on iPad — the pairing Bsky Dreams
ships and measured on the device. An ordinary iPhone and the closed Duo
therefore never reach compact height, so no screen needs a phone-on-its-side
layout. If the device shows the inner display boxed or letterboxed, this is the
first rule to re-check.

13.11 **The strip is the system's; no custom chrome.** With the iOS 27.1 SDK the
Duo moves the status bar, the tab bar, toolbar items and the back button into
the strip by itself, because they are the system `TabView` and system
toolbars. Nothing of ours is drawn there and no Duo-only bar is ever built
(Bsky Dreams' custom rail drew into the content and was removed at the owner's
direction: *"No custom interfaces should be used instead of the elements that
are specifically built for the DUO."*). Three tabs stay a tab bar (§2.2).

13.12 **Art under the strip: nothing to extend.** The page is a flat paper
colour already drawn under every safe area (`ignoresSafeArea`); no hero or
backdrop art reaches the trailing edge, so `backgroundExtensionEffect()` has
nothing to do. A future full-bleed image that touches that edge adopts it.

13.13 **Deliberately not adopted** (revisit on the physical Duo):
- `.sidebarAdaptable` (§2.2, §13.11).
- A second window on the inner display: `AppStore` is app-global (one game
  engine, one set of tab paths), so two windows would play one game twice.
  `UIApplicationSupportsMultipleScenes` stays false until there is per-scene
  state (Bsky Dreams declined for the same reason).
- Making the game HUD a system navigation bar: it would add a bar row on every
  phone and push the answers down in exactly the short windows this section
  exists for. Its quit button clears the corner instead (§13.7).
- Hinge-angle effects (`onHingeChange`): Apple says effects only, never layout;
  none is worth adding to a quiz.
- Tabletop- or pose-specific layouts: Apple says never.
- `ArrangementView`: the two-column screens are one view, not a
  primary/secondary pair, and `ColumnsLayout` keeps identity across a fold,
  which switching containers did not (Bsky Dreams).
- Duo App Store screenshots (1398 x 2034 outer, 2007 x 2853 inner): required
  from April 2027 for 27.1-SDK builds; made on the device or in Device Hub.

13.14 **Seeing it.** A change under §13 is looked at on the Duo closed, open in
landscape, open in portrait, partly folded, and folded/unfolded mid-game, and
on an iPad at regular width, before it is called done. The siblings' capture
lessons apply: `devicectl` screenshots the OUTER display unless given the
inner display's id, and XCUITest needs UI Automation enabled on the device.

---

## §14 — Dynamic Type and accessibility (binding, 2026-12-12)

Owner, 2026-12-12: *"It seems like we really need to support dynamic text and
other more modern versions of the design across platforms. Let's try to solve
for all of that."* Before this, every piece of the app's own text was a fixed
point size: a reader who set a larger text size got larger Settings rows and
an unchanged game. These rules make the text follow the reader, keep the
default-size look exactly as designed, and keep every screen usable through
the largest accessibility size (AX5). They apply to the app, its sheets and
covers, the shared `Core/Views` the iPhone uses, and the iMessage extension.

14.1 **The ramp is system text styles on iOS.** `Tidbits.TypeRamp` maps L1–L6
to `largeTitle` / `title2` / `headline` / `body` / `footnote` /
`subheadline` in SF Rounded at the ramp's weights. At the default size these
are 34 / 22 / 17 / 17 / 13 / 15 pt — the old fixed values, except L3, which
is 17 for 18. **macOS and tvOS keep their fixed sizes** behind `#if os`:
the Mac's text styles are much smaller (body is 13pt) and tvOS has no Dynamic
Type, so a shared text-style ramp would shrink the Mac and change nothing on
the TV.

14.2 **A display size is `.scaledFont(size, weight:, design:)`.** A hero score,
a room code, an icon sized to its card: these are not ramp levels, but they
still grow. `scaledFont` (`Design.swift`) is a `@ScaledMetric` modifier that
grows the size with the nearest text style (30pt+ with largeTitle, 13pt with
footnote …) and honours any `dynamicTypeSize` cap above it. On macOS and tvOS
it returns the fixed size. The iMessage extension has its own copy (it does
not link Core). A `Font` value cannot read the environment, so a fixed
`Font.system(size:)` in iOS UI is now always a bug.

14.3 **Capping is the exception, and each cap is named.** A dense element
that cannot reflow without stopping being itself stops growing at a stated
size, and nothing else does:
- The game HUD (quit, streak, score, clock) and the Versus strip — AX2: they
  sit above the question and past AX2 would take the screen the question needs.
- The Live joiner's header strip — AX2; its pick-a-category board — AX1 (a
  categories x tiers grid; the big screen carries the same board).
- The host remote's four verbs — AX2 (the prompt above them still grows).
- The Club paywall's pinned plans — XXXL: they ride a bottom inset, and past
  XXXL three plans filled the screen and truncated their own names.
- The iMessage compact drawer — AX1 (Messages fixes its height; expanded, all
  of it scales).
- Decorative glyphs beside text — a card's leading icon, a disclosure chevron,
  a numeral in a fixed disc — stop at XXXL (`glyphGrowthCap()`): past that every
  point they take is a point the words beside them need. **Text is never
  capped this way.**
- The "TIDBITS" wordmark, room codes and one-word category labels shrink to their line
  (`minimumScaleFactor`) rather than truncate: they are one word.
VoiceOver reads every capped element in full.

14.4 **Layouts reflow; they never clip.** At large sizes:
- A row of peers (Surprise/Customize, the More-ways tiles, stat boxes, stake
  chips, the Night setup's who's-playing pair, plan/price, legal links)
  becomes a column at AX1 through `ReflowStack` — ONE `AnyLayout` whose kind
  changes, never `if large { VStack } else { HStack }`, so state survives a
  text-size change exactly as it survives a fold (§13.3).
- A row whose title and trailing value compete (Records' history, bests,
  domains, badges, calibration; Atlas rows; Night setup's round steppers;
  the decay row's button) puts the value under the title at AX1, also with
  `ReflowStack`.
- Grids widen their floor with the text (`@ScaledMetric` on the adaptive
  minimum, capped so a phone reaches one column) and fixed-count grids drop a
  column (Match Up values 2→1, Profile stats 2→1, the Link Wall 4→2 from XXL, 1 from AX2). A row may reflow earlier than AX1 when its words need it (Surprise/Customize at XXXL).
- `lineLimit(1)` on content is lifted at the accessibility sizes; fixed
  widths that hold text (`frame(width: 22)` rank columns) become
  `@ScaledMetric` or `minWidth`.
- A "Spacer, message, Spacer, buttons" screen (round intro, Pass & Play
  hand-off and turn score, onboarding slides, a shared quiz) becomes
  `PinnedActionPage`: the message centres in a scroll view that scrolls once
  it is too tall, and the actions stay pinned below it.

14.5 **Two columns fall back to one at the accessibility sizes.** §13.4's two
columns need regular width AND ≥700pt AND a non-accessibility text size
(`ReadableWidth.allowsTwoColumns`): at AX1+ a half-width column holds three
words a line. It is the same `ColumnsLayout` with `twoColumns` false — a
parameter change, so nothing is rebuilt.

14.6 **Every control is labelled and reachable.** Icon-only buttons carry an
accessibility label (quit, leave, close, favourite, add/remove player,
move up/down, play/pause clip). Selected chips carry `.isSelected`. Custom
composites (score/streak pills, the clock bar, stat boxes, calibration rows,
the answer grid) read as one element with a label and value; a revealed
answer says "Correct answer" / "Your answer, wrong" rather than only turning
green or coral. A tap target is at least 44pt: where the visual is smaller
(the 38pt quit sticker, a text "Cancel"), `expandedHitTarget()` grows the hit
shape without moving the layout. A tap gesture that does something is a
`Button` (the profile avatar). A context menu's verbs are also
`accessibilityAction`s.

14.7 **Reduce Motion is honoured.** Movement gives way to a cross-fade when
`accessibilityReduceMotion` is on: the reveal card slides in only without it,
the auto-scroll to the reveal jumps, the Link Wall's wrong-guess shake is
skipped and its solved row fades instead of scaling, and the iMessage
celebration already appears without its spring.

14.8 **Seeing it.** A change under §14 is looked at on a real device at the
default size (the look must not move) and at least at AccessibilityL and
AccessibilityXXXL, launching with
`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`.
Look for: truncation (an ellipsis), clipping (a cut-off last line), a word
broken mid-letter, a control below the fold that cannot be scrolled to, and
two columns at an accessibility size.

14.9 **Timed rounds: the Relaxed timer** (Decision 065, the WEB-DESIGN §9.5
rule; applies to iPhone, iPad, Mac and Apple TV). Settings > Gameplay >
Relaxed timer, off by default, key `tidbits.relaxedTimer`. On,
`GameEngine.clockScale` doubles each per-question clock in solo games. It never
applies to the Daily, Time Attack's global clock, CPU and online matches, friend
duels, Live rooms (or the Mac's rehearsal of one) or a host-paced night: the
engine refuses the Daily, a global clock and host pacing, and a shared-clock
caller passes `sharedClock: true`. Scoring is unchanged: speed is measured
against the mode's standard clock. The setting is read as each game starts.
