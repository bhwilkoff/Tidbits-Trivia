# Tidbits Trivia — Web Design (BINDING)

**Binding.** Quote the rule number before proposing any new view, tab,
card, modal, or data path in the web app. If no rule fits, propose a NEW
rule first. Companion to `PARITY.md`, the sibling design docs, and
`web-platform-patterns` (the mechanics this doc does not restate: view
system, service worker, CSS gotchas, headless verification). The
platforms share *verbs*, never *idioms*; when a rule below inverts a
sibling rule, that inversion is deliberate.

The web app is the **canonical link target** for shares from every
native platform — every `tidbits://…` has an `https://…` twin
(`DEEP_LINKS.md`).

## §1 Principles

- **§1.1 The web feels like the web.** Zero install, shareable,
  phone-first, works from a cold URL. Never port an iOS/tvOS chrome
  pattern; use the platform's own primitives (`<dialog>`, Popover API,
  `:has()`, container queries) before any custom JS
  (`native-platform-first`).
- **§1.2 No framework, no build step.** Vanilla HTML/CSS/JS in `/`,
  served raw by GitHub Pages (`main`, root). Revisit only if the app
  passes ~20 components.
- **§1.3 State stays in the browser.** Records, streaks, presets, and
  the review queue live in `localStorage` via `js/store.js` — no
  backend, no analytics, no third-party scripts. All API calls go
  through `js/api.js`; nothing else calls `fetch` directly.
- **§1.4 Mobile-first density.** Every media query is `min-width`; test
  375px before 720px. Density comes from removing chrome, not adding it
  (`mobile-first-density-design`). Breakpoints are written in `em`
  (`30em`, `45em`) so a reader with a larger browser text size gets the
  narrower layout; the reading measure is `42.5rem` (680px at the default
  size) and two-column pages widen to `70rem` (§9.3).
- **§1.5 Learning first.** Records exists so a player can revisit what
  they missed and compete against their past self — a door to curiosity,
  not a scoreboard dump (CLAUDE.md "Why we build").

## §2 Shell & routing

- **§2.1 Three content tabs, hard set: Play · Create · Records**
  (`TABS = ['play','create','records']`, `app.js:17`). Settings is NOT a
  tab — it is a section at the foot of Records (`settingsSection`,
  `app.js:603`). *(Parity note: iOS/tvOS/Android order the middle two
  Records·Create; web is Create·Records. Harmonize deliberately or leave
  noted — do not silently flip.)*
- **§2.2 One render path.** `render()` swaps `<main>` to
  `viewHome()`/`viewCreate()`/`viewRecords()` and calls the matching
  `bind*()` to wire events (`app.js:50-53`). A view's event handlers are
  (re)bound on every render; per-view listeners must not leak across
  swaps.
- **§2.3 Canonical share URLs are paths** (`/item/…`, `/daily`, etc.),
  forwarded into the app by `404.html`. The native Share buttons emit
  these — never change the shape; shipped apps depend on it
  (`DEEP_LINKS.md`).
- **§2.4 Deep links and game launches never leave the SPA shell.** A
  round runs inside the same document (the `.game` surface), not a new
  page.

## §3 Surfaces (the only allowed shapes)

- **§3.1 Home** = one Quick Play hero (`.banner.hero`) → Surprise /
  Customize pair → **Join a game card** (`.banner.join-banner-cta`,
  R-JOIN-1 — the second thing on Home, opens `#/live`; a `/live/{code}`
  link lands in the player with the code) → Daily card → Trivia Night
  card → "More ways to play" tiles → native-app promo foot (R-HOME-1,
  `styles.css:329`). One primary action; pickers live in the Customize
  modal.
- **§3.2 Records** = the dashboard (§5). **A summary, never a full
  ledger.**
- **§3.3 Create** = topic field → generated quiz.
- **§3.4 Card list** = a vertical stack of `.card`s. The canonical
  content surface.
- **§3.5 Grid** = `.cat-grid` / chip grids for pickers (`1fr 1fr`,
  widening to 3-up at 720px).
- **§3.6 Game** = the `.game` flex column (HUD → question → options),
  one surface for every mode.
- **§3.7 Modal** = `<dialog showModal>` ONLY (the Records drill-in
  sheets, Customize, Night entry). **No `position: fixed` overlays** —
  they break Safari's compositor at the Dynamic Island (§7.2). **Every
  dialog MUST set `margin: auto`** — a modal `<dialog>` centers via the
  UA's `inset: 0 + margin: auto`, and the global `* { margin: 0 }` reset
  silently kills it, pinning the popup to the top-left corner (the
  2026-07-03 "popups appear in the corner" bug).
- **§3.7a Every dialog** gets a 44px close button in a sticky header and
  closes on a backdrop click (`dressDialogs`, `app.js`). A destructive
  step asks with `confirmDialog`: the safe answer has focus.
- **§3.8 Buttons:** `.btn` is neutral. `.btn-primary` (coral) marks the one
  main action of a screen or dialog; Cancel and Close are `.btn-quiet`.

### The joker on the web joiner (rule R-JOIN-2, 2026-09-10)

A2.14 on the phone's browser: while the pub carries `jokerRounds`, the play
screen shows a "YOUR JOKER" box with a native `<select>` of the rounds still
ahead (a native control before a custom one — CLAUDE.md); choosing one writes
`jokers/{uid}` and the label reads "YOUR JOKER · Round 3". Once that round has
begun the box turns into a dashed "Played on Round 3 — every point there counts
double" and cannot move. The pick is read back on join so a reload keeps it. No
box at all when there is nothing to play.

## §4 The chunky card (`.card`) — binding

The 90s-sticker surface: thick ink border + a hard 5px offset shadow,
baked into `.card` (`styles.css:52-56`).

- **§4.1 Every stacked chunky element carries a bottom gutter that
  CLEARS the shadow.** `.card`/`.banner`/`.btn`/`.tile` all draw
  `box-shadow: 5px 5px 0`, which bleeds into whatever follows. A
  `margin-bottom` (or parent gap) of merely the shadow height reads as
  "squished" — use ≥ ~16px so there is real air, not a 3px sliver. This
  bit twice on 2026-07-03: the `.game-row` history cards shipped flush
  (no margin), and Home's `.banner` (8px) + `.quick-actions` (0) let the
  Quick-Play/Surprise/Daily shadows collide. Every stacked element gets a
  gutter; none is exempt.
- **§4.1a The top bar fits its narrowest target.** Brand + all three tab
  labels must fit at 360px (mobile-first compact sizing), scaling up at
  ≥480px — never let a tab clip off-screen (the "Records tab cut off"
  bug).
- **§4.1b A one-item grid fills its row.** `.home-tiles` uses
  `auto-fit`/`minmax` so the single web tile spans full width instead of
  sitting half-width beside an empty column.
- **§4.2 One canonical cell per list** (small multiples): every history
  row is `.game-row`, every domain row is `.topic-row`, every answer is
  `.ans-line`. A variant folds back with a class, not a new layout.
- **§4.3 Row padding is consistent and generous.** Row cards use ≥14px
  internal padding; content never butts against the border. Feature
  cards (hero, banners) use 18–20px.

## §5 Records — a dashboard, not a ledger (rule R-REC-1)

Mirrors iOS-DESIGN §5.3–5.6 as the web idiom.

- **§5.1 Records summarizes and drills in; it never dumps.** The tab
  shows an at-a-glance summary; detail lives behind drill-in modals
  (`openRecap`/`openDomain`/`openBests`, `app.js:704-730`).
- **§5.2 Fixed order:** streak banner → lifetime stat row → recent games
  (bounded) → "Your knowledge" → calibration (if any) → personal bests →
  facts to review (bounded) → Settings.
- **§5.3 Progressive disclosure is the core rule.** Each long list shows
  a **bounded preview + a "See all" affordance** opening the full set in
  a `<dialog>`:
  - **Recent games**: show the **3 most recent**, then "See all N games"
    opening the full history in a modal. Never `recs.slice(0, 40)`
    inline (`app.js:623`) — that inline dump is the kitchen-sink bug.
  - **Personal bests**: one row per mode actually played.
  - **Your knowledge**: the 7 domains shown in full (bounded, and the
    learning surface); each drills into a domain modal.
  - **Facts to review**: cap the inline preview (≤8).
- **§5.4 The full-history modal is a light list**, not 40 shadowed
  cards — divider/row separation, no per-row hard shadow (density §1).
- **§5.5 Drill-ins are `<dialog>` modals, never new views** (§3.7). A
  row that opens detail shows a chevron; one that doesn't, doesn't.

## §6 Look

- **§6.1 Tokens are CSS custom properties** in two blocks at the top of
  `styles.css`: light (`:root, .theme-light`) and dark Die-cut
  (`:root[data-theme="dark"], .theme-dark`), value-for-value the Apple
  `Tidbits.Palette` (DARK-MODE-DESIGN §4, §12). Warm cream / warm charcoal
  `--color-bg`, ink text, the seven pops (same fills in both modes). **No
  colour literal outside those blocks** — not in CSS, not in an inline
  `style=`, not in the stylesheets `live.js` and the Night host inject. A
  pop's hex may appear in JS only as category DATA, and reaches the screen
  through `popOn()` / `popText()` (§9.1). Never a seventh hue.
- **§6.2 Brand vs semantic split is absolute.** `--color-primary`
  (coral) = CTA/chrome; `--color-accent` (blue) = links/interactive;
  `--color-mint`/`--color-primary` = correct/wrong *content* meaning; a
  category's pop = *content* meaning only. Never a brand color for
  meaning, never a semantic color as chrome.
- **§6.3 Six type levels** (`.page-title`/`.section`/`.body-strong`/
  body/`.muted`/tabular). System rounded font stack — **no webfonts** (no
  build step, no FOUT). Refuse a seventh level.
- **§6.4 Density from removing chrome**: a card is its content plus at
  most one meta line. No decorative dividers where spacing suffices.

## §7 Platform truths (Safari + PWA)

- **§7.1 Layout skeleton is fixed:** `body { height: 100dvh; display:
  flex; flex-direction: column; overflow: hidden; }` + `.main { flex: 1;
  overflow-y: auto; min-height: 0; }` (`styles.css:26-46`). NO
  `viewport-fit=cover`.
- **§7.2 No `position: fixed` overlays** — modals are `<dialog>`; toasts
  are `position: absolute` inside the scroll container (`styles.css:273`).
- **§7.3 Service worker**: shell cache-first; **bump the SW cache
  version on every shipped change** (`web-platform-patterns`).
- **§7.4 Image fallbacks retry** on jittered backoff before a local
  typographic placeholder — never a broken tile (picture-round art,
  `styles.css:167`).

## §8 Parity discipline

- **§8.1** Update `PARITY.md` in the same change set as any user-facing
  feature; proposals/commits quote these rule numbers.
- **§8.2** A feature that lands differently from a sibling is the native
  *web* idiom of the same verb — name the rule it mirrors or inverts.
- **§8.3 Headless-verify before "done"** — real JS in a Node DOM shim +
  pixel-measured screenshots; headless Chrome's virtual-time budget
  distorts timers (`web-platform-patterns`).

## §9 Appearance, text size, wide screens, timing (binding, 2026-12-12)

The web port of DARK-MODE-DESIGN (approved Direction A, "Die-cut") and of
the iOS modernization (Decisions 062, 063), plus the cross-platform timing
rule (Decision 065). Implementation notes in Decision 066.

### §9.1 Dark mode and the Appearance setting (R-WEB-DARK-1)

- **The theme is resolved before first paint.** `js/theme.js` is a classic
  script loaded synchronously in `<head>` (index and every standalone page).
  It reads `localStorage['tidbits.appearance']` (`system` | `light` |
  `dark`, the Apple key), resolves System with `prefers-color-scheme`, and
  sets `<html data-theme="light|dark">`. No cream flash for a dark reader,
  and a live OS switch is followed while the choice is System.
- **`<meta name="color-scheme" content="light dark">`** plus two
  `theme-color` metas scoped by media query; with an override, `theme.js`
  rewrites both to the chosen canvas.
- **Settings > Appearance** is the first row of Settings (foot of Records,
  §2.1): System / Light / Dark as a native radio group styled as chips
  (`.seg`), caption "System follows your device. Pick Light or Dark to keep
  Tidbits one way." `?appearance=dark|light` forces it for one load and is
  never stored (the web twin of `-tidbits.appearance`).
- **Light islands.** A card filled with a pop keeps its fill in both modes,
  so its text is the pop's `on` colour (ink on coral, yellow, mint, pink,
  teal; white on blue and grape), set by the `.on-*` island rules, which
  also repoint `--color-ink`/`--color-ink-soft` for everything inside. The
  Quick Play hero TITLE stays white on coral (large text, D4); the lines
  under it are ink. `.btn` is coral, so button labels are ink.
- **A pop as text** uses its `-text` token (`--color-coral-text` …), never the
  fill: category labels (`popText()`), "Answer:" lines, links
  (`--color-blue-text`), error and warning lines.
- **Big screen.** The web Night host overlay (the screen the room sees) does
  not follow the laptop: it takes the host's "Big screen: Dark / Light"
  choice in its lobby (`localStorage['tidbits.projector.theme']`, default
  Dark, the Mac key) by putting `.theme-dark`/`.theme-light` on the overlay.
- Pictures are never re-tinted; in dark they are dimmed 10% (§6 of the
  dark-mode doc). Share output on the web is text (emoji grids), so there
  is no share image to pin light.

### §9.2 Text follows the browser's text size (R-WEB-TYPE-1)

- **Every font size is `rem`**; nothing sets `html { font-size }`, so the
  browser's text-size preference flows through. Identical to the old px at
  the 16px default.
- A box that holds text never has a fixed height: `min-height` in rem, or
  none. Icon boxes and round markers (`.topic-ic`, `.ans-seal`, the
  expedition marker, the avatar) are sized in rem so the glyph inside grows
  with it; inline SVG icons are `1em`.
- Rows that hold a label and a value wrap (`flex-wrap`); fixed column
  counts become `auto-fit` grids with a rem floor (stat row, match values,
  store buttons, Link Wall), so at 200% a row of three becomes one column
  instead of clipping.
- **The bar: no clipped text and no horizontal scroll at 375px at 150% and
  200% (WCAG 1.4.4).** The top bar wraps its tabs to a second line rather
  than clipping.

### §9.3 Wide screens (R-WEB-WIDE-1)

- **Two columns only where the Apple app has them** (Decision 062): Home
  (the R-HOME-1 run down to Join | Daily, Trivia Night, more ways, Club),
  Records (how you have played | what you know, Settings last), Results
  (score and stats | the recap, only when there is a recap), and the game
  (question | answers). Everything else stays one column at the reading
  measure.
- **Markup is `.cols > .col + .col`, phone order = declaration order.** The
  switch is a container query on the page scroller (`container: page`),
  `@container page (min-width: 45rem)`: a tablet (768px) gets two columns,
  a phone or a 200% text size keeps one, because the query is in rem.
- **The game goes two-column only in a short, wide window**:
  `(min-width: 45em) and (orientation: landscape)`; the question column is
  sticky so the prompt stays beside the answers.
- **Foldables:** with two viewport segments
  (`horizontal-viewport-segments: 2`) the columns sit one per screen with
  the hinge in the gap (`env(viewport-segment-*)`). Unverified on hardware.

### §9.4 Keyboard, names, targets, motion (R-WEB-A11Y-1)

- `:focus-visible` draws a 3px `--focus-ring` outline on everything; no
  `outline: none` without a `:focus-visible` replacement.
- Every icon-only control has an accessible name (quit, reorder arrows,
  close, avatar, rename, add-friend); the tab bar is `nav[aria-label]` with
  `aria-current`.
- Interactive targets are at least 44px (tabs, chips, the game's quit
  button, reorder arrows, close buttons, selects, text links used as
  buttons).
- Revealed answers carry a ✓ / ✕ glyph and a screen-reader phrase, never
  hue alone (coral vs mint is a red/green pair).
- `prefers-reduced-motion` stops every animation and transition.
- Link Wall tiles and Expedition titles never truncate: tiles wrap whole
  words and the board drops to three or two columns at large text;
  expedition titles wrap.

### §9.5 Timed rounds: the Relaxed timer (Decision 065, all platforms)

- **Settings > Relaxed timer**, off by default, key
  `tidbits.relaxedTimer`. On: every per-question clock is **doubled** in
  solo rounds (every mode, a solo Trivia Night, shared and created
  quizzes, Club modes).
- **Not applied** where someone else shares the clock or the clock is the
  score: Time Attack, CPU and online matches, friend duels, Live rooms.
- **Scoring is unchanged.** The speed bonus is always measured against the
  mode's standard clock, so the extra time earns no points; a correct
  answer after the standard clock still earns the base 100.
- **The Daily is not included** (owner question open): it feeds a shared
  board, so it keeps the standard clock for everyone.

