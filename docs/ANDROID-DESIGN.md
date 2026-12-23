# Tidbits Trivia — Android Design (BINDING)

**Binding.** Quote the rule number before proposing any new screen,
route, sheet, card, or data path in the Android app (`android/`). If no
rule fits, propose a NEW rule first. Companion to `PARITY.md`, the
sibling design docs, and `android-production-gotchas` (the mechanics this
doc does not restate). The platforms share *verbs*, never *idioms*; when
a rule below inverts an iOS/tvOS rule, that is the Material idiom of the
same verb.

All UI is Compose under
`android/app/src/main/java/com/learningischange/tidbitstrivia/`. The two
load-bearing files are `ui/AppRoot.kt` (shell + nearly every screen) and
`data/Tidbits.kt` (domain model + `Store`).

## §1 Principles

- **§1.1 Android feels like Material.** The feature set matches the other
  platforms; the expression is Material 3 — `NavigationBar`,
  `FilterChip`, `ModalBottomSheet`, `Switch`. Never port iOS/tvOS chrome;
  never hand-roll where an M3 component exists (`native-platform-first`).
- **§1.2 Compose-only, single Activity, edge-to-edge.** One
  `MainActivity` → `setContent { AppTheme { AppRoot() } }`
  (`MainActivity.kt:18`). No Fragments, no XML beyond the splash theme.
  `minSdk 29`.
- **§1.3 State stays on the device.** Records/streaks/presets persist via
  `Store` over SharedPreferences; the corpus is bundled JSON loaded into
  memory (`data/Tidbits.kt`). *(Current architecture, stated honestly:
  no Room/FTS5, no ViewModel/UiState/Event, no Hilt — screens hold state
  inline with `mutableStateOf`. The `dbVersion`/`produceState`
  invalidation discipline from `android-production-gotchas` does not
  apply here because there is no SQLite read layer. If a Room catalog
  ever lands, that discipline becomes binding — amend this rule then.)*
- **§1.4 Mobile-first density.** Density from removing chrome
  (`mobile-first-density-design`). Designed at phone width first; the same
  screens adapt to tablets, foldables and resizable windows by §9 and to
  large text by §10.
- **§1.5 Learning first.** Records lets a player revisit misses and beat
  their past self — a door to curiosity, not a dump (CLAUDE.md "Why we
  build").

## §2 Navigation shell

- **§2.1 Three content tabs, hard set: Play · Records · Create** via an
  M3 `NavigationBar`, shown only on the three tab routes. Settings is NOT
  a tab — it is behind the gear in Home's top bar (`Route.Settings`). A new
  tab requires amending this rule.
- **§2.1a The bar becomes a rail where Material puts one** (2026-12-12): from
  medium width (600dp, `currentWindowAdaptiveInfo().windowSizeClass`) the
  same three destinations are an M3 `NavigationRail` on the leading edge,
  vertically centred, still only on the tab routes. The rail sits in a `Row`
  BESIDE the one `Scaffold`, so swapping bar for rail on a fold or resize
  never rebuilds the screen. Not `NavigationSuiteScaffold`: it would own the
  content insets and the "bar only on tab routes" rule, and its content-slot
  identity across type changes is not guaranteed. TV keeps the bar it was
  bench-verified with (a rail changes every D-pad path).
- **§2.2 One sealed `Route` back stack.** Navigation is a
  `mutableStateListOf<Route>` (`AppRoot.kt:78`); every destination is a
  `Route` case dispatched in one `when (current)` (`:122`). New
  destinations extend `Route` — never an ad-hoc overlay. *(Jetpack
  Navigation / `NavigationSuiteScaffold` arrive only when route
  complexity or adaptive layout demands them — propose the rule change
  first.)*
- **§2.3 System back pops the stack** (`BackHandler`, `:116`); a tab tap
  clears the stack to that root (`:120`). A live Night tears down its
  session before popping (`:155`).
- **§2.4 Deep links land in an inbox.** `MainActivity.routeFor()` maps
  `tidbits://…` / `https://tidbitstrivia.com/…` to a token that
  `AppRoot`'s `LaunchedEffect(deepLink)` consumes once (`:103-114`). New
  entry points extend this inbox, never push routes from outside the
  composition. **Every deep-link host/path you emit must be declared in
  the manifest intent-filter** or external opens fail silently; App Links
  need the Play App Signing SHA-256 in `assetlinks.json`
  (`store-submission-playbook`).

## §3 Surfaces

- **§3.1 Home** = "TIDBITS" wordmark + settings icon → Quick Play hero
  (coral, one action, R-HOME-1) → Surprise/Customize pair → **Join a game
  card** (teal, R-JOIN-1 — the second thing on Home; opens `NightJoin`,
  and a `/live/{code}` App Link opens it with the code remembered) →
  Daily card (yellow, play-once → archive) → Trivia Night card → "More
  ways to play" tiles (Pass & Play, Online Multiplayer) (`AppRoot.kt`).
  Pickers live in the `CustomizeSheet` `ModalBottomSheet`, never on Home.
- **§3.2 Records** = the dashboard (§5). **A summary, never a full
  ledger.**
- **§3.3 Create** = topic field → generated quiz (`:1186`).
- **§3.4 Game** = `GameScreen` phase machine on `GameState.phase`
  (`:560`); one `PlayingScreen` for every mode, with a mode-specific
  input panel.
- **§3.5 Card list** = a vertical `Column` of `ChunkyCard`s — the
  canonical content surface.
- **§3.6 Sheet** = `ModalBottomSheet` for pickers and every Records
  drill-in (`RecapDialog`, `DomainDrillDialog`, `BestAttemptsDialog`).

## §4 The chunky card — binding

`ChunkyCard` (`AppRoot.kt`) = a `Surface` with an 18dp rounded shape, a
2.5dp `Edge` border (the die-cut) and a hard 5dp offset `Slab`.

- **§4.1 The hard offset slab ships (2026-12-12).** A `drawBehind` rounded
  rect offset 5dp in the `shadow` token, under every `ChunkyCard`, matching
  iOS/web. It stays near-black in dark (DARK-MODE-DESIGN §3.1): the cream
  edge carries the boundary, the slab the depth. Answer rows, chips and
  sheet rows are not `ChunkyCard`s and carry no slab (the light-list rule).
- **§4.2 Stacked cards carry a consistent gutter.** Card lists separate
  items with a fixed `Arrangement.spacedBy` / `Modifier.padding` — no
  list is exempt (the flush-stack "squished" bug the iOS/web docs also
  forbid). Once the offset shadow exists (§4.1), the gutter must clear it.
- **§4.3 One canonical cell per list** (`GameHistoryRow`, `TopicRow`,
  answer rows) with generous, consistent internal padding — content never
  butts the border. Stable `key`s on every `LazyColumn`/`LazyGrid`.

## §5 Records — a dashboard, not a ledger (rule R-REC-1)

Mirrors iOS-DESIGN §5.3–5.6 as the Material idiom. **`RecordsScreen`
(`AppRoot.kt:963`) currently dumps `records.take(40)` inline plus every
domain and every scored mode — the same kitchen-sink bug as iOS. This
rule is the fix.**

- **§5.1 Records summarizes and drills in; it never dumps.** Detail lives
  behind `ModalBottomSheet` drill-ins (`:1097`, `:1114`, `:1130`).
- **§5.2 Fixed order:** streak → lifetime stat row → recent games
  (bounded) → "Your knowledge" → calibration (if any) → personal bests →
  facts to review (bounded).
- **§5.3 Progressive disclosure is the core rule:** each long list is a
  **bounded preview + a "See all" affordance** opening the full set in a
  sheet:
  - **Recent games**: the **3 most recent**, then "See all N games"
    opening the full history — never `records.take(40)` inline.
  - **Personal bests**: one row per mode actually played.
  - **Your knowledge**: 7 domains in full (bounded, the learning
    surface).
  - **Facts to review**: cap the preview (≤8).
- **§5.4 The full-history sheet is a light list** (divider rows, no
  per-row hard shadow), not 40 stacked cards.

## §6 Theme

- **§6.1 Brand theme by default; dynamic color is OFF by default,
  opt-in via Settings** (Android 12+ only). Material You recolours the
  ACCENTS only (primary, the selection container); the board (page, cards,
  edge, slab) stays the brand's in both modes.
- **§6.2 Tokens in `ui/theme/Color.kt`, the only file that may hold a colour
  literal**: the `Pops` (coral `#FF5C5C`, blue `#2D5BFF`, grape `#7C4DEF`
  (D4: `#8B5CF6` failed white text), yellow, mint, pink, teal), and the
  neutral `TidbitsColors` set, one instance per appearance (DARK-MODE-DESIGN
  §4, Direction A "Die-cut"): `bg` `#FBF3E4`/`#2A2521`, `bgDeep`
  `#F3E7CE`/`#1E1A17`, `surface` `#FFFFFF`/`#3A342E`, `surfaceRaised`
  `#FFFFFF`/`#453E37`, `ink` `#1A1714`/`#F7EFE2`, `inkSoft` `#6B6157`/`#C8BDAE`,
  `border` (the sticker edge) `#1A1714`/`#E6DCCB`, `shadow` (the slab)
  `#1A1714`/`#080706`, `onInk`, `wrongTint`, `selectionTint`. `AppTheme`
  provides them through `LocalTidbits`; read them as `Ink`, `InkSoft`,
  `Edge`, `Slab`, `OnInk`, `WrongTint`. The M3 roles are mapped onto the
  same values (`background`=bg, `surface`, `surfaceVariant`=bgDeep for
  recessed plates, `surfaceContainerLow`=bg for sheets,
  `surfaceContainerHigh`=surfaceRaised for dialogs, `outline`=inkSoft), so
  stock components sit on the same board. Never a seventh hue, never a raw
  `Color.White`/hex at a call site (QR plate and module are named tokens).
- **§6.3 Brand vs semantic split is absolute.** Primary = coral CTA fill;
  blue = interactive (links and every `TextButton` use `linkButtonColors()`,
  blue text); `Pops` category accents = content meaning only;
  `AppSemantics` = status only.
- **§6.3a Text on and of pops is computed, never written** (D4). On a fill:
  `onAccent(fill)` for body text (whichever of ink or white contrasts more:
  ink on coral/teal/pink/yellow/mint, white on blue/grape), `onAccentTitle`
  for 20sp+ titles and icons (white where it clears 3:1: coral, blue, grape).
  Inside a `ChunkyCard` the same pair is `popBody` / `popTitle`. A pop used
  AS text is `accentText(pop)`: the measured text variant per mode
  (DARK-MODE-DESIGN §4 dark, §12.1 light values). Default `Button`s on coral
  are ink text (`onPrimary` = ink).
- **§6.3b A light pop card is a light island** (DARK-MODE-DESIGN §12.3).
  `ChunkyCard(fill)` measures its fill's luminance composited over the
  surface (never a colour equality); above 0.2 in dark mode it resolves its
  content in light tokens (`LightIsland`), so `Ink` inside the yellow Daily
  card stays ink while the card still wears the cream edge and dark slab.
- **§6.4 M3 typography styles only, six levels** (`Type.kt`
  displaySmall → bodySmall, mapped to M3 slots); refuse a seventh
  (CLAUDE.md density rule). **Wire the brand font (gap):** `Type.kt:16`
  still uses `FontFamily.Default` with a FILL-IN TODO — Android does not
  yet match the iOS rounded typeface. Ship the brand font so the type
  ramp reads as one system across platforms.
- **§6.5 M3, not M3 Expressive (current).** Standard `MaterialTheme`.
  Adopting M3 Expressive is a deliberate future decision, not a drift.
- **§6.6 Settings > Appearance: System / Light / Dark** (default System, key
  `tidbits.appearance`), an M3 `SingleChoiceSegmentedButtonRow` leading
  Settings, with "System follows your device. Pick Light or Dark to keep
  Tidbits one way." **No wrong-theme flash:** `MainActivity` reads the choice
  synchronously before `setContent`, paints the window background in the
  resolved `bg`, and on API 31+ calls `UiModeManager.setApplicationNightMode`
  so the system splash, dialogs and the `values-night` window background
  follow the in-app choice. The XML theme is `DayNight`. System-bar icons
  follow the RESOLVED theme from `AppTheme` (edge-to-edge, no deprecated
  bar-colour APIs). `--es tidbits_appearance dark|light` forces one debug
  launch without touching the saved choice.
- **§6.7 Android TV is always dark** (D7, the tvOS rule): no Appearance row
  on TV, and the theme resolves dark whatever the system says.
- **§6.8 Content is never re-tinted.** Pictures sit on the recessed `bgDeep`
  plate and are dimmed ~12% in dark only (`PictureDim`); QR codes are black
  on a white plate in every mode; revealed answers carry a check or a cross
  as well as mint/coral (never hue alone).

## §7 Out of scope on Android v1 (intentional — next wave)

Glance widgets + App Shortcuts; M3 Expressive adoption; splitting two
columns on a foldable's hinge (§9.7). Each ships later with a reason —
never partially, never silently.

### Phone host remote (G6, 2026-09-10)

R-REMOTE-1 **The remote is reachable from the join screen** ("Hosting? Drive the
night from this phone") — the host is already standing in the room with the
join code on the projector; a separate host tab would hide the one verb they
need. R-REMOTE-2 **The room code never authorises**: pairing needs the six-digit
PIN the laptop shows, the pair screen says so, and an unpaired host accepts
nothing. R-REMOTE-3 **Four verbs, thumb-sized** — Reveal, Next, Skip, Scores —
with the current prompt above them so the host reads the question off the
phone, not the projector behind them. Mirror of the web remote (`js/live.js`).

## §9 Adaptive layout: tablets, foldables, resizable windows (binding, 2026-12-12)

The Android port of iOS-DESIGN §13 and WEB-DESIGN §9.3 (Decisions 062, 066).

- **§9.1 Layout keys on the measured width and the font scale, never the
  device.** Two columns need at least 700dp of content width × the font
  scale (`ReadableWidth.twoColumnFloor`), measured by the layout itself; the
  rail (§2.1a) keys on the window size class. A phone, an unfolded
  foldable, a tablet in split screen and a resized Chromebook window get the
  same answer for the same space.
- **§9.2 A fold, resize, rotation or text-size change moves views; it never
  rebuilds them.** One layout type in every window: `ColumnsLayout`
  (`ui/Adaptive.kt`) chooses one or two columns at MEASURE time, children
  declared in phone order and tagged `Modifier.secondColumn()`. Never
  `if (wide) Row else Column` around state. `MainActivity` handles
  `orientation|screenSize|smallestScreenSize|screenLayout|keyboard|keyboardHidden|navigation|uiMode|density|fontScale`
  itself, so the activity is not recreated and the back stack, the game in
  progress, a typed answer and an open sheet survive.
- **§9.3 Which screens go two columns** (same list and reasons as iOS-DESIGN
  §13.4): **Home** (the R-HOME-1 run, Surprise/Customize and Join on the
  left; Daily, Trivia Night, More ways and the Club door on the right; the
  wordmark spans both); **Records** (streak, lifetime, recent games and
  personal bests left; Your knowledge, badges and calibration right);
  **Results** (score, stats, share and Play Again / Done left; Tidbits to
  remember and Tough ones you nailed right; one column when there is nothing
  to remember); **the game** and **the live-night joiner** (§9.4). Everything
  else keeps one readable column.
- **§9.4 The question beside its answers in a wide, short window.** When the
  window is wider than tall and has two-column room, `PlayingScreen` puts the
  stimulus (round banner, category, picture, question, the Sweep grid) in the
  first column and the response (stake, answers or answer panel, the reveal,
  Next) in the second; the HUD spans both. A tall window reads top to bottom.
  The live-night joiner (`LiveRoomScreen`) splits the same way, as iOS
  `LiveJoinView` does: round line, picture, clip, prompt and countdown first;
  wager, joker, answer surface and reveal second; team and score span both.
  Its lobby, break, pick-a-category board and wrap stay one readable column.
  Its picture drops from 220dp to 150dp in a window under 480dp tall, so the
  prompt under it stays on screen.
- **§9.5 Readable widths.** Every other screen root caps at 640dp
  (`Modifier.readable()`, placed after `verticalScroll` so the margins still
  scroll), a single form or decision (Join, round intro, Pass & Play
  hand-off, onboarding, the host remote) at 520dp, a two-column screen at
  1120dp. TV is exempt: its layouts were tuned for the ten-foot screen.
- **§9.6 Seeing it.** Phone, a 7" and a 10" tablet in both orientations
  (`adb shell wm size`/`wm density` on the bench phone), and a fold/resize
  mid-question: the answer, timer and scroll survive.
- **§9.7 Not adopted:** splitting the columns on a foldable's hinge
  (`windowPosture.hingeList`) — no foldable on the bench to verify it, and
  `wm size` cannot simulate a hinge; tabletop/book posture layouts (Apple
  and Google both say effects only).

## §10 Font scale and accessibility (binding, 2026-12-12)

The Android port of iOS-DESIGN §14 / WEB-DESIGN §9.2, through 200%.

- **§10.1 Text is `sp`; nothing that holds text has a fixed height or
  width.** Buttons use `heightIn(min = …)`, number badges `sizeIn(min…)`,
  rank columns `widthIn(min…)`. A `.height(n.dp)` is only for a bar, a dot,
  a divider or a `Spacer`.
- **§10.2 Rows of peers stack at 150%+** (`largeText()`): Surprise/Customize,
  the More-ways tiles and every stat-box row are ONE `FlowRow` whose
  `maxItemsInEachRow` drops to 1, a parameter change, never a different
  container.
- **§10.3 Two columns fall back to one as text grows**: the two-column floor
  is 700dp × font scale, so 200% text on a tablet reads as one column.
- **§10.4 One word shrinks rather than breaks**: the TIDBITS wordmark
  auto-sizes to its line (`TextAutoSize.StepBased`). Text is never capped.
- **§10.5 Grids drop columns**: the Link Wall goes 4 → 2 columns at 130% and
  → 1 at 180%, and to fewer columns at any size when the longest word would
  not fit a tile (as WINDOWS-DESIGN §5.12), so a word is never split. Tiles
  grow to fit their words (no fixed tile height, no line cap).
- **§10.6 Every control is labelled and reachable.** Icon-only controls have
  a `contentDescription`; toggle rows are one `toggleable` (Role.Switch)
  stop; section titles are headings; the game HUD reads as one element
  ("3 / 10, 7 seconds left, streak 2, score 240"); a revealed answer says
  "Correct answer" / "Your answer, wrong". Targets are at least 48dp.
- **§10.7 Seeing it:** default, 130% and 200% (`adb shell settings put
  system font_scale 2.0`), phone and tablet widths, both appearances. Look
  for an ellipsis, a cut-off last line, a word broken mid-letter, and two
  columns at 200% on a phone.

## §11 Timed rounds: the Relaxed timer (Decision 065)

- **§11.1 Settings > Relaxed timer**, off by default (key
  `tidbits.relaxedTimer`), under Gameplay. On: every per-question clock is
  doubled in solo rounds (every solo mode, a solo Trivia Night, created and
  shared quizzes, Club modes).
- **§11.2 Not applied** to the Daily (a shared board), Time Attack and
  Survival's global clock, CPU and online matches, friend duels, Live rooms
  and hosted nights. Resolved once where `GameScreen` builds the
  `GameState`; a global clock or host pacing refuses it inside the engine.
- **§11.3 Scoring is unchanged**: the speed bonus is measured against the
  mode's standard clock (`standardBudget`), so extra time earns no points.

## §8 Parity discipline

- **§8.1** Update `PARITY.md` in the same change set as any user-facing
  feature; proposals/commits quote these rule numbers.
- **§8.2** A feature that lands differently from a sibling is the native
  *Material* idiom of the same verb — name the rule it mirrors or
  inverts. **Emulator-verify a release build before "done"**
  (`android-production-gotchas`).
