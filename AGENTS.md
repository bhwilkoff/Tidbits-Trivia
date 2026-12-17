# Tidbits Trivia — Agent Project Context

## Why we build

Every feature in this app is built in service of human learning and
growth — not to replace thinking, but to deepen it. At each decision
point, ask: does this design invite the user to engage more fully,
think more critically, or connect more meaningfully? If a feature
makes a person more passive, reconsider it. If it opens a door to
curiosity or collaboration, prioritize it. The goal is never a slick
product — it is a tool that makes someone more human.

**Before implementing any feature**, invoke the
`learning-orientation-design` skill — the four-question test that
operationalizes this paragraph.

---

## How we build

This project follows a methodology that lives in **skills**, which
Claude Code loads from the plugins registered in `.claude/settings.json`
(`universal-app-skills` and `swift-ios-skills`), named `plugin:skill`
(`app-method:learning-orientation-design`); names below are bare. The
template repository, `bhwilkoff/UniversalAppTemplate`, holds the skill
files for other tools. Don't re-derive these patterns; invoke the skill
when its trigger matches. This file is every agent's one source: Claude
Code imports it in `CLAUDE.md`, and Antigravity reads it directly but
cuts at 24,000 bytes, so long detail lives in `docs/AGENT-NOTES.md` and
the docs linked here, never in this file.

| When | Skill |
|---|---|
| Starting any feature change | `feature-shipping-discipline` |
| Proposing UI / IA work | `binding-design-doc-discipline` |
| Designing any view (any platform) | `mobile-first-density-design` + `native-platform-first` |
| Adding a list / grid / sheet / shelf | `universal-feature-states` |
| Shipping a feature on ANY platform | `cross-platform-parity-discipline` |
| Planning a new platform, or sequencing the buildout | `multiplatform-expansion-method` |
| Designing/changing shared backend data the clients consume | `shared-data-plane-contract` |
| Video/audio streaming from hosts you don't control | `resilient-media-streaming` |
| Sync, sign-in, favorites/progress across devices | `per-ecosystem-sync-islands` |
| Preparing an Apple store submission (iOS / iPadOS / macOS / tvOS) | `docs/APPLE-SUBMISSION-CLI.md` FIRST — the FULL ship is CLI now, including creating the version and submitting for review (no Connect session). Plus `cloud-appstore-submission` + `docs/CLOUD-SUBMISSION.md` for the build leg. |
| Preparing a Play submission (Android AAB) | `play-cli-submission` (CLI-only: the `edits` transaction via `tools/submit-play.sh`) |
| Preparing a Microsoft Store submission (Windows MSIX) | `docs/WINDOWS-STORE-SUBMISSION.md` (DEFAULT = `gh workflow run windows-store.yml -f submit=true -f commit=true`; bootstrap is one-time and DONE — first submission is in certification) |
| Designing / building the macOS app | `macos-platform-patterns` FIRST (NavigationSplitView shell, player-as-root, AppKit seams, sandbox) |
| Designing / building the Windows app | `native-platform-first` + `docs/WINDOWS-DESIGN.md` (binding) + `docs/WINDOWS-PLAYBOOK.md` (Avalonia/FluentAvalonia shell, headless-PNG observability, `windows-latest` IS the box — Decision 045) |
| Logging an architecture decision | `architectural-decision-log` |
| User pushback after 3+ iterations of "still broken" | `3d-feature-debug-loop` |
| Building or extending device/fleet test automation | `autonomous-fleet-testing` skill + `docs/AUTONOMOUS-FLEET-TESTING.md` (the METHOD) + `docs/DEVICE-QA-SUITE.md` (this fleet) |

Platform-specific skill triggers: the Web trigger is below; the iOS / iPadOS, tvOS, Android, and Windows triggers open their sections of `docs/AGENT-NOTES.md`.

- **Web**: `web-platform-patterns` is the umbrella — view system,
  URL state, service worker, IndexedDB, image fallback chains, CSS
  gotchas, headless verification. Design skills under `KUI:<name>`;
  `frontend-design` for component-level work.

---

## Platform notes (Apple, Android, Windows)

The Apple (iOS / iPadOS / macOS / tvOS, one universal target), Android,
and Windows sections of this file, with each platform's skill triggers
and the tvOS and macOS guardrails, live in `docs/AGENT-NOTES.md`. Read
the section for a platform BEFORE touching that platform; its rules bind
exactly as if they were written here. The load-bearing ones in a line:
never `buttonStyle(.plain)` on tvOS; tvOS writes only to Caches, tmp, and
App Group containers; Core never imports per-platform UI; every Worker or
Storage call refreshes the JWT first; Android is Compose-only with
Material components first; Windows is Avalonia with the headless-PNG
harness gated on `windows-latest`; no third-party Swift packages; version
bumps on every ship, from `AppVersion.xcconfig`.

---

## Debugging philosophy

**Do not iterate blindly on behavior you cannot observe.** When a
feature does not work correctly and the root cause is not
immediately clear from reading the code, the first move is
diagnostics — not another implementation attempt.

1. **Add observability before another implementation.** Write what
   you *expect* to see vs. what would *indicate* the bug.
2. **Isolate layers** — verify each independently before changing
   any. The bug is in the layer whose actual output diverges from
   its expected output, not in the layer above or below.
3. **Use `print` (or `console.log` / `Log.d`), not `os.Logger`.**
   Print lands in the Xcode console / Android Studio Logcat /
   browser DevTools immediately with zero setup.
4. **For invisible UI bugs, add a temporary visual overlay.** When
   the user can't share a console (real device, sim screenshot
   workflow, a TV across the room), render a debug overlay so the
   relevant numbers appear directly on the screenshot. This is
   doubly important on tvOS, where interaction bugs (focus,
   animation, video) can't be reported any other way.
5. **For visual / 3D bugs you cannot directly observe, build an
   offline sim.** Render to PNG and `Read` the result before
   shipping — see `3d-feature-sim-validation`. On Android the
   analog is Compose `@Preview` + Roborazzi screenshot tests. On
   the web, execute the real JS in a Node DOM shim and
   pixel-measure screenshots — headless Chrome's virtual-time
   budget distorts timers and AbortSignal.
6. **Make diagnostics permanent but env-gated when the bug class
   recurs.** A flag like `APP_PLAYBACK_DIAG=1` that turns on
   structured log lines costs nothing when off and saves a full
   re-instrumentation next time. One-off diagnostics still get
   removed before declaring a fix complete.
7. **Drive the app to a known state for screenshots.** Env hooks
   like `APP_START_TAB` / `APP_START_ITEM` (no-ops in production)
   let `simctl launch` / `adb shell am start` open any screen
   directly — the backbone of both debugging and store-screenshot
   generation.

If user pushback returns after 3+ iterations of "still broken,"
that's the signal to invoke `3d-feature-debug-loop` and reset to
research-agent + observable-evidence discipline. Stop trying fixes;
start measuring.

**Simulator/emulator discipline:** boot ONE simulator or emulator
at a time — parallel-booting wedges both. The simulator is also
*lenient* in ways real hardware is not (tvOS lets Application
Support writes through; devices crash with EPERM) — anything that
touches the filesystem, entitlements, or sync needs a real-device
check before "done."

---

## What this app does

Tidbits Trivia is a trivia game built from Wikipedia: solo play, a daily
set, hosted live nights and multiplayer, for people who want to learn
something while they play.

Available as a **web app**, a **native iOS/iPadOS app**, a **native
Apple TV (tvOS) app**, a **native Android app**, a **native macOS app**,
and a **native Windows 10/11 app** — **six native experiences, one
feature set**. macOS (5th, Decision 042) rides the universal Apple
target; **Windows (6th, Decision 046) is a fully supported channel** —
built in Avalonia/C#/.NET, at ~full parity with the Mac app, and
shipping to the Microsoft Store via the same CLI shape as Apple/Play
(first submission is in certification). When adding to one platform,
note the equivalent work in SCRATCHPAD.md and update PARITY.md
(cross-platform matrix) + `docs/WINDOWS-PARITY.md` (the Windows per-item
tracker).

**Feature parity, not design consistency.** Web feels like the web.
iOS feels like iOS. macOS feels like a Mac (pointer + keyboard + menu
bar). tvOS feels like the living room. Android feels like Android.
Windows feels like Windows (Fluent + Mica, pointer + keyboard, the
taskbar). The verbs are identical; the idioms aren't.

Not every app needs all six. Decide the platform set in M0 and
record it in DECISIONS.md — tvOS earns its place when the content
is lean-back (video, music, ambient, photos); skip it when the app
is inherently lean-in (text entry, productivity). Windows earns its
place because desktop trivia is lean-in and Avalonia makes a $0,
CI-only pipeline real (Decision 045). A skipped platform is a 🚫
column in PARITY.md with a reason, not a deletion.

---

## Web app

**Stack**: Vanilla HTML/JS — no framework, no build step. Custom
CSS, mobile-first. Firebase for
rooms and identity, a Cloudflare Worker for server work.
GitHub Pages static hosting, branch `main`, root `/`.

**Key directories**:
- `/` — root: index.html, CLAUDE.md, SCRATCHPAD.md, DECISIONS.md
- `/css/styles.css` — single main stylesheet
- `/js/api.js`, `/js/app.js` — API abstraction + view system
- `/assets/` — static assets (shared with iOS + tvOS + Android)

**Run locally**: `python3 -m http.server 8080` → visit
http://localhost:8080. Deploy: push to `main`; GitHub Pages serves
automatically.

**Conventions** (the load-bearing ones — see skills for the rest):
- All API calls through `js/api.js` — never `fetch` directly
  elsewhere
- CSS custom properties in `:root` in `styles.css`
- Mobile-first; all media queries use `min-width`
- No inline styles
- Error states must be user-visible (not just console logs)
- **URL-driven state is the web's superpower** — every surface gets
  a shareable canonical URL; filters live in query params. The web
  app doubles as the canonical link target for shares from every
  native platform: every `appname://item/x` has an `https://…/item/x`
  twin (see DEEP_LINKS.md).

**Safari layout pitfall** (codified in the bundled CSS):
`body { height: 100dvh; display: flex; flex-direction: column;
overflow: hidden; }` with `main { flex: 1; overflow-y: auto;
min-height: 0; }`. NO `viewport-fit=cover`. NO `position: fixed`
overlays — they break Safari's compositor at the Dynamic Island.

**Modern web APIs to reach for first** (skip the npm dep / custom
fallback):
- `<dialog showModal>` for all modals — native focus trap + ESC
- Popover API (`popover="auto"`) for dropdowns + tooltips
- View Transitions API for cross-view animations
- Container Queries (`@container`) for component-level responsiveness
- CSS `:has()` to kill JS class-toggle patterns
- Web Share API with `clipboard.writeText` fallback
- MediaSession API for lock-screen / media-key controls on any
  playing media
- `prefers-reduced-transparency` / `prefers-reduced-motion`
  overrides for every blur / animation

---

## Shared design system

**Design tokens** — keep the copies in lockstep (macOS shares the Apple
`Core/` copy — no separate Mac palette):

| Token | Web | Apple (iOS/macOS/tvOS Core) | Android | Windows |
|---|---|---|---|---|
| Primary | `--color-primary` in `:root` | `Tidbits.Palette.coral` / `Pop.coral` in `Design.swift` | `BrandPrimary` in `ui/theme/Color.kt` | `BrandPrimary` in `App.axaml` (+ FluentAvalonia `.accent`) |
| Surface | `--color-surface` | `Tidbits.Palette.surface` | `BrandSurface` | `BrandSurface` / `Border.card` |

The palette lives in `Tidbits.Palette` (`Core/Design/Design.swift`), with
the same values in the web, Android and Windows copies above. **Every neutral
is a light/dark pair** (docs/DARK-MODE-DESIGN.md, Direction A "Die-cut",
Decision 064); pop fills are the same in both. Apple is done; web, Android and
Windows are pending.

```css
:root {                     /* light      dark (Die-cut) */
  --color-bg:       #FBF3E4;  /* #2A2521  warm cream paper / warm charcoal */
  --color-surface:  #FFFFFF;  /* #3A342E  one step above the page */
  --color-ink:      #1A1714;  /* #F7EFE2  text */
  --color-border:   #1A1714;  /* #E6DCCB  the sticker edge: cream die-cut in dark */
  --color-shadow:   #1A1714;  /* #080706  the offset slab stays dark */
  --color-primary:  #FF5C5C;  /* same      coral CTA (one coral everywhere, D5) */
  --color-accent:   #2D5BFF;  /* #93AAFF  blue interactive (fill stays #2D5BFF) */
}
```

**Typography hierarchy**: three weights × two sizes = six levels.
Refuse a seventh; refactor instead. See `mobile-first-density-design`
for the discipline.

| Level | Web class | iOS `Font.TextStyle` | tvOS | Android M3 token | Windows (`App.axaml`) |
|---|---|---|---|---|---|
| L1 Page title | `.view-heading` | `.largeTitle` | `.title1` (57pt) | `displaySmall` | `TextBlock.view-heading` (34/Black) |
| L2 Section header | `.section-header` | `.title2` | `.title3` (38pt) | `headlineSmall` | `.section-header` (20/Bold) |
| L3 Emphasized body | `.body-strong` | `.headline` | `.headline` | `titleMedium` | `.body-strong` |
| L4 Body | `.body` | `.body` | `.body` (29pt — the 10-ft floor) | `bodyMedium` | `.body` |
| L5 Caption | `.caption` | `.caption` | `.caption1` (25pt) | `labelMedium` | `.caption` |
| L6 Tabular | `.tabular` | `.body.monospacedDigit()` | same | `bodySmall` w/ tabular | `.tabular` |

tvOS uses the same six levels but its own ramp — system tokens only,
never hardcoded sizes. 29pt is the body floor at ten feet; Dynamic
Type does not exist on tvOS.

**Density rule**: density comes from removing chrome, not adding
decoration. Test at 375px before 1440px. On tvOS the analogue is
**focus does the work** — the focused card is the chrome; surrounding
cards should be quiet, and brightness is reserved for the focused
element.

---

## Binding design docs (they exist — treat as binding)

Every platform now has a **binding** design doc under `docs/`
(authored 2026-07-03 from the QuintAppTemplate per-platform
templates, adapted to Tidbits' real trivia domain and shipped code):

- `docs/iOS-DESIGN.md` — iPhone/iPad (three tabs, chunky-card system,
  Records-as-dashboard rule R-REC-1).
- `docs/WEB-DESIGN.md` — the web viewer + canonical link target.
- `docs/tvOS-DESIGN.md` — the dark-first living-room surface
  (`TVTheme`, focus contract) — deliberately inverts the iOS look.
- `docs/ANDROID-DESIGN.md` — Material 3, brand-first theme.
- `docs/macOS-DESIGN.md` — the Mac app; leads with §0, the UIKit-guard
  compile rule.

The `binding-design-doc-discipline` skill defines the workflow:
**quote the rule number before proposing UI work; fix the doc first,
then fix the feature.** Proposals and commits cite rules, e.g. "per
iOS-DESIGN §5.4."

The sibling docs share a shape: the cross-platform **principles** are
identical; the **idioms** diverge. Load-bearing inversions are stated
in-doc (tvOS `.buttonStyle(.plain)` kills focus / iOS `.plain` is
correct; tvOS dark-first / iOS+web+macOS cream sticker) — never
"harmonize" them into a bug.

---

## Cross-platform feature parity

**Single source of truth: `PARITY.md`.** Every user-facing feature
gets a row showing web / iOS / tvOS / Android status with a Notes
column for deltas. The `cross-platform-parity-discipline` skill
carries the full workflow, including the **periodic parity audit**
(walk every shipped feature and ask "is this row in the matrix,
and is every cell honest?") — audits catch silently-false cells
that day-to-day updates miss.

When shipping a feature on one platform, mirror it on the other
platforms in the same change set where feasible. The parity rule
is **same verb, native idiom**.

---

## Shared data plane (if your app has one)

If multiple clients consume the same content/data (a catalog, a
feed, a corpus), build it ONCE as a published data plane and make
every client a consumer — no client re-implements the pipeline,
re-derives flags, or re-hosts the data. Author
`docs/DATA-CONTRACT.md` from
`docs/templates/DATA-CONTRACT-template.md` the moment the second
client exists. The `shared-data-plane-contract` skill carries the
full pattern (publishing, CORS/Range realities for the browser,
ETag refresh, additive evolution, merge-guarded mutations).

---

## How we collaborate

The patterns below are what make sessions across this project
*compound* instead of starting from scratch each time.

**The memory ratchet.** Your agent keeps a persistent memory (Claude
Code's auto memory, a Gemini memory file, or a notes file). Use it. When
the user **corrects an approach** ("don't do X"), save it as a feedback
memory with a `**Why:**` line. When the user **validates a
non-obvious choice** ("yes, exactly that"), save it too — quiet
confirmations matter as much as corrections. When the user shares
**project state**, save as a project memory with the date. Keep an index
of those memories as your at-a-glance map.

**Fix the doc first, then the feature.** When a binding design doc
and a feature proposal conflict, **the bug is in the doc**. Update
the rule first, get alignment, then ship the feature.

**Trust but verify.** Subagent summaries describe what the agent
*intended*, not necessarily what it *did*. After delegating
research or implementation, check the actual diff before reporting
work as done.

**Auto-pace decisiveness.** When the user invokes a task and the
direction is reasonably inferable, make the call and keep going.
Reserve clarifying questions for actually blocked decisions only
the user can make.

**Context is never a reason to stop.** Do not end a loop, defer a
finding, or narrow scope because the context window is filling —
it is summarized automatically and the work continues in the next
one. Keep going, or `/compact`. A long task ends when there is
nothing left worth finding, which is a judgement about the WORK:
on this repo, "found something significant this tick" has meant
the answer is no. (2026-08-01: a `/loop` was ended for this reason
after finding a real bug on every single tick, and had to be
restarted.) The one legitimate caution is a large irreversible
change made in a hurry — do it carefully, or do it next tick;
don't stop.

**Verify before declaring done.** If you can run the app, run it.
If you can't directly observe the result, build an offline sim
that produces a PNG you can `Read`. Type checks and tests confirm
code correctness, not feature correctness. "Compiles" is not
"works." On a multi-platform repo this also means: **after touching
any shared file, re-build every platform that consumes it** — the
tvOS build going green after an iOS change is part of "done."

**Capture the ratchet.** When a recurring failure mode surfaces,
the fix lands in DECISIONS.md or a memory — not just in the
immediate code. The lesson is the deliverable.

**Session log discipline.** SCRATCHPAD.md's session log is
append-only: state found → work done → state left. A scratchpad
that drifts behind the code is worse than no scratchpad — when you
discover drift, fix the Current State section first, then work.

---

## Standing instructions

- **Read the relevant skill before re-deriving a pattern.** The
  plugin skills exist because the patterns came from real
  iteration. Invoke by name; don't paraphrase.
- **Commit messages quote the user's request verbatim** when
  applicable. See `feature-shipping-discipline`.
- **DECISIONS.md leads with WHY, not WHAT.** Lead with the rule,
  then `**Why:**`, then `**How to apply:**`. See
  `architectural-decision-log`.
- **Don't add features beyond what's requested.** Fix only the bug.
- **Don't refactor surrounding code.** Scoped diffs.
- **Default to writing no comments.** Only add one when the WHY
  is non-obvious — a hidden constraint, a subtle invariant, a
  workaround for a specific bug.
- **No emojis in code or commits** unless explicitly requested.
- **Always ensure cross-platform parity.** When shipping on one
  platform, mirror on the others in the same change set where
  feasible AND update PARITY.md. Don't ship one and wait to be
  asked. A platform you can't reach right now gets ⏳ with a note,
  never silence.
- **Update SCRATCHPAD.md "Out of scope" when rejecting an idea.**
  The discipline that prevents re-litigating next session.
- **AGENTS.md stays under 24,000 bytes.** A new platform rule goes in
  `docs/AGENT-NOTES.md`, never in this file.

---

## Current state

See `docs/OWNER-PLAYBOOK.md` for every step blocked on the OWNER (accounts,
keys, signatures, product decisions) — one page, ordered by what unblocks
what. See `SCRATCHPAD.md` for active milestone + open questions. See
`DECISIONS.md` for architecture decisions. See `PARITY.md` for
feature parity across web / iOS / tvOS / Android.

**Real-hardware QA:** `python3 tools/qa_suite.py` grades every scenario from the
glass across the bench — Apple TV, iPad 12.9, iPhone 12, Pixel 8a, Fire TV, the
onn Android TV dongle, the Mac app and the web (Windows has its own runner,
`tools/win_run.py`, and is not yet in the sweep). Read
`docs/AUTONOMOUS-FLEET-TESTING.md` for the METHOD (external-observation doctrine,
the blind-instrument failure, hooks-are-coverage, wire-vs-glass, assert-the-artefact,
and the tier ladder) and `docs/DEVICE-QA-SUITE.md` BEFORE changing a harness or
adding a scenario — it carries the three rules that decide whether the loop is worth
running (calibrate thresholds against a real capture, never copy one; an assertion
that cannot fire is not an assertion; assert the artefact, not the app's opinion of
it), the tier table for picking the cheapest honest check, and the known limitations,
so they are not re-diagnosed. Android needs the **debug** APK installed: the QA hooks
are `BuildConfig.DEBUG`-gated, and against the release build every scenario silently
lands on Home and passes.
