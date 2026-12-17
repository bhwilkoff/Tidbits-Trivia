# Tidbits Trivia — Claude Code Project Context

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
when its trigger matches.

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

Platform-specific skill triggers:

- **iOS / iPadOS**: `ios-production-gotchas` FIRST when a symptom
  matches (presentation races, dark-mode legibility, layout blowups,
  background audio, "works on simulator") — it carries the
  cross-cutting lessons from three shipped apps. Framework depth
  lives in the Apple framework skills (`all-ios-skills`: swiftui-patterns,
  swiftui-navigation, swiftdata, ios-networking,
  swiftui-liquid-glass, app-intents, widgetkit, etc.).
- **tvOS**: `tvos-platform-patterns` BEFORE any UI / focus / layout /
  animation / image-pipeline / persistence work. The generic SwiftUI
  skills cover most of tvOS, but the focus engine, ten-foot rules,
  the writable-directory trap, and the shelf/hero/detail recipes are
  tvOS-only and were learned the hard way. Once the tvOS app passes
  ~3 core screens, bootstrap a project `docs/tvos-playbook.md` from
  the skill's reference file.
- **Android**: `android-production-gotchas` FIRST (data-version
  keying, the contradictory-WHERE empty-grid class, deep-link inbox,
  swap ritual). For framework depth, install the Android skill stack
  into `~/.claude/` (see README.md → "Adding the Android skill
  stack"), then `chrisbanes:<name>`, `rcosteira79:<name>`, etc.
- **Web**: `web-platform-patterns` is the umbrella — view system,
  URL state, service worker, IndexedDB, image fallback chains, CSS
  gotchas, headless verification. Design skills under `KUI:<name>`;
  `frontend-design` for component-level work.
- **Windows**: `docs/WINDOWS-PLAYBOOK.md` FIRST (the pipeline) +
  `docs/WINDOWS-DESIGN.md` (binding). The load-bearing lessons are in
  the memories `windows-ci-is-the-machine` (Decision 045: there is NO
  free Windows VM — `windows-latest` IS the box, driven via
  `windows-repl.yml`; plus the `CopyPixels` RGBA/BGRA trap) and
  `windows-platform-initiative`. Avalonia 12 + FluentAvalonia 3 +
  .NET 10; observe every UI change with the headless-PNG harness and
  gate on `windows-latest` — "renders on the Mac head" is never
  "correct on Windows" (Mica, chrome, DPAPI, Win32 interop, LibVLC
  natives are Windows-only). Structure Windows-only work so the
  BEHAVIOUR is a pure function and the platform call is a thin
  Windows-guarded edge (`Win32HostInterop`, `VideoFrameSink`).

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

## Apple apps (iOS / iPadOS / macOS / tvOS) — one universal target

**Stack**: Swift 6, SwiftUI (`@Observable`, **iOS 26 / macOS 26 / tvOS 26
baseline**), SwiftData for local persistence, Keychain for
credential storage, URLSession direct to API (no third-party
packages).

iOS 26 / macOS 26 / tvOS 26 are the floor. Use the 26-era native APIs
directly — Liquid Glass, `Tab(role: .search)`,
`TabView(.sidebarAdaptable)`, `scrollEdgeEffectStyle`,
`.matchedTransitionSource` + `.navigationTransition(.zoom)` — without
`@available` guards. Don't write iOS 17/18 workarounds.

**One Xcode target serves iPhone, iPad, Mac, AND Apple TV** (Decision
013, amended for macOS by Decision 042). Shared logic lives in `Core/`;
per-platform UI lives in `iOS/`, `macOS/`, and `tvOS/` groups behind
`#if os(iOS)` / `#if os(macOS)` / `#if os(tvOS)` guards. Production
experience: ~60–70% of an app's Swift is platform-agnostic (models,
networking, query layer, game/queue logic, sync) — the universal target
makes that reuse real instead of aspirational, and every platform rides
the same CloudKit private database for free household sync. **macOS is
the cheapest platform to add** once the universal target exists: the
whole Core comes for free, and only the shell (a `NavigationSplitView` +
menu-bar Mac app, NOT the iOS app resized) is new. See `apple/README.md`
and the `macos-platform-patterns` skill for the exact setup.

**Project structure** — Xcode Cloud compatible:

```
/                          ← repo root
├── AppName.xcodeproj/     ← at root (Xcode Cloud requirement)
├── AppName/
│   ├── App/               ← entry point (#if os branches)
│   ├── Core/              ← platform-agnostic: Models, Networking,
│   │                        Store, query/queue/sync logic
│   ├── iOS/               ← iPhone/iPad views (#if os(iOS))
│   ├── macOS/             ← Mac views (#if os(macOS)) — NavigationSplitView shell
│   ├── tvOS/              ← Apple TV views (#if os(tvOS))
│   └── Resources/
├── AppVersion.xcconfig    ← shared version numbers (all Apple targets)
├── ci_scripts/            ← Xcode Cloud build scripts
├── index.html, css/, js/  ← Web app
└── android/               ← Android module (sibling — different toolchain)
```

**Critical conventions** (from production lessons across four
shipped apps — see the plugin skills for depth):

- **All API calls through a shared singleton** — never URLSession
  directly from views
- **Auth state owned by one manager** — views read via `@Environment`
- **Global nav state in `@Observable` store** with one
  `NavigationPath` per tab; ONE shared destination registry
  (`navigationDestination` declared in a single place all tabs
  apply) — never per-view destinations. This is what lets any
  surface push any screen from any tab.
- **Deep links / intents land in an inbox**, consumed by the root
  view once foregrounded — external entry points never mutate the
  router directly.
- **Version numbers via `AppVersion.xcconfig` only** — never edit
  through Xcode identity panel (creates per-target overrides)
- **No third-party Swift packages** — Apple frameworks only
- **URL routing via `.onOpenURL`** for both Universal Links and
  custom schemes — NOT `.onContinueUserActivity`
- **Refresh JWT before every Worker / Storage / Edge Function call**
  — auth SDK's auto-refresh only covers its own HTTP path
- **Core/ never imports per-platform UI.** When Core logic needs
  app state, define a protocol in Core and conform the app store to
  it — this is what keeps Core compiling for every os() target.
- **Never put a fill-mode image (`scaledToFill`) inside a
  `frame(maxWidth: .infinity)`** — the frame adopts the oversized
  cover dimensions and blows the layout (intermittently, because it
  depends on which artwork loads). Ambient/hero art goes in
  `.background` + `.clipped()`, which cannot influence layout.

### tvOS-specific guardrails (read `tvos-platform-patterns` first)

- **Never `buttonStyle(.plain)` on tvOS** — destroys focusability.
  Use `.borderless`, `.card`, or a custom `ButtonStyle`.
- **tvOS can only write to `Library/Caches`, `tmp`, and App Group
  containers** — Application Support writes crash on device (and
  pass on the simulator, so you won't see it until hardware).
  SwiftData's default store location crashes too: build the
  ModelContainer with an explicit App Group `ModelConfiguration`
  and fall back to in-memory so the app always launches.
- **Reset a tab's `NavigationPath` when the user leaves it via the
  sidebar** — otherwise tab state pollutes the next visit.
- **Initial-focus views (heroes, first-tab landings) claim focus
  exactly once** (a `hasClaimedInitialFocus` guard) — a bare
  `.task { focused = true }` re-fires when lazy views recycle and
  yanks focus back mid-browse.
- **SourceKit phantom errors are stale index, not real.** Trust
  `xcodebuild`, not editor squiggles. `@Query` macro views can
  cascade unrelated "Cannot find X in scope" errors across a file.
  (You'll see this on `macOS/` files too until macOS is a real build
  destination — `AppStore`/`Tidbits` resolve fine once it is.)

### macOS-specific guardrails (read `macos-platform-patterns` first)

The Mac shell is built and shipping (`TidbitsTrivia/macOS/`). When
changing it:

- **macOS is a pointer + keyboard + menu-bar + resizable multi-window
  app, NOT the iOS app resized.** Reuse Core verbatim (AppStore, the
  game engine, RecordsStore, the corpus); rebuild only the shell.
  `#if os(iOS)`-guard any Core symbol that touches UIKit.
- **Shell = `NavigationSplitView`** (a sidebar `Section` enum feeding
  ONE `NavigationPath` → a single detail column), not the iOS per-tab
  stack. Menu-bar `.commands` are first-class (⌘N new game, ⌘, opens
  Settings — Settings rides the app menu, never a sidebar row).
- **A game in progress REPLACES the window root** — never an
  `.overlay`/`.fullScreenCover` on the split view (its toolbar +
  sidebar toggle bleed through). The iOS game-overlay pattern maps to
  "swap the window root."
- **Same fill-image layout trap as iOS** — a resizable-window hero is
  full-width 16:9 aspect-*fit* with NO `maxHeight` cap; art rides
  `.background`/`.overlay` + `.clipped()`.
- **Never bare `AsyncImage` for picture-round art** — route through one
  `ImagePipeline` (decoded `NSCache` + a capped `URLSession`); decode
  non-RGB → sRGB once (`Image(nsImage:)`'s Metal path renders grayscale
  as a white box).
- **Mac App Store** needs App Sandbox (narrow scopes), hardened
  runtime, an app-icon set, and `PrivacyInfo.xcprivacy`. Submission is
  the same cloud path as iOS/tvOS plus a **3rd-Party-Mac-Installer
  cert** for `.pkg` signing (`gh workflow run appstore-build.yml -f
  platform=mac`; see the `cloud-appstore-submission` skill).

---

## Android app

**Stack**: Kotlin 2.1.21 + Jetpack Compose + Material 3 / **Material
3 Expressive**. `minSdk = 29` (Android 10), `targetSdk = 36`
(Android 16). Hilt + Ktor + Coil 3 + Navigation 3 + Room + DataStore.
No XML, no AppCompat, no legacy ActionBar — **Compose-only**.

**Project structure**:

```
android/
├── settings.gradle.kts, build.gradle.kts, gradle.properties
├── gradle/libs.versions.toml             ← version catalog (single source of truth)
├── app/                                  ← composition root (single-module bootstrap)
│   ├── build.gradle.kts
│   ├── proguard-rules.pro
│   └── src/main/
│       ├── AndroidManifest.xml
│       ├── java/com/example/appname/    ← rename to your reverse-DNS package
│       │   ├── MainActivity.kt
│       │   ├── app/AppNameApplication.kt
│       │   ├── ui/AppRoot.kt
│       │   ├── ui/theme/{Theme.kt, Color.kt, Type.kt}
│       │   └── data/ApiClient.kt
│       └── res/
└── scripts/sync_shared_assets.sh         ← mirror /assets/ → app/src/main/assets/
```

**Critical conventions** (the load-bearing ones; ANDROID-DESIGN.md
and the Android skill stack carry the depth):

- **Material Components first.** Exhaust M3 / M3 Expressive before
  any custom Composable. `SearchBar` before custom search;
  `ModalBottomSheet` before custom drag-from-bottom;
  `NavigationSuiteScaffold` before a hand-rolled width-class switch;
  `SharedTransitionLayout` + `sharedBounds` before a custom hero
  zoom.
- **Single Activity + Compose Navigation.** One `MainActivity`,
  hosts a `NavHost`, no Fragments.
- **UDF / state hoisting**: immutable `data class UiState` per
  screen; sealed-interface `Event`s; ViewModel injected at screen
  Composable only; pass `uiState` + `onEvent` lambda down.
- **All network calls through a shared Ktor client (Hilt
  singleton)** — Composables / ViewModels never use `HttpClient`
  or `OkHttpClient` directly.
- **Every Worker / Storage / Edge Function call calls
  `refreshIfNeeded()` first** — same rule as iOS, via an OkHttp
  interceptor on the shared client.
- **Stable keys on every `LazyColumn` / `LazyVerticalGrid`** —
  non-negotiable for large lists.
- **Tink-encrypted DataStore for secrets** — never
  SharedPreferences. EncryptedSharedPreferences is deprecated.
- **`edge-to-edge` mandatory** at `targetSdk >= 35`. Honor
  `WindowInsets` via `Scaffold`.
- **Predictive back gesture** must work. `BackHandler` only for
  unsaved-changes confirmation.
- **Adaptive layouts via `currentWindowAdaptiveInfo()`** — every
  screen declares compact / medium / expanded behavior.
- **Brand theme by default; dynamic color opt-in.**
- **Version bump on every ship** — `versionCode` + `versionName`
  in `app/build.gradle.kts` (same idiom as iOS xcconfig). Keep
  `versionName` in lockstep with the iOS marketing version.
- **Media playback = Media3/ExoPlayer + MediaSession** from day
  one — lock-screen controls are a parity row, not a polish item.
- **Release signing**: upload keystore lives in `~/keystores/`,
  credentials in `~/.gradle/gradle.properties` — NEVER in git.
- **Declare EVERY deep-link host/path you emit.** A share link or
  App Link route that isn't in the manifest's intent-filter fails
  silently for external opens — audit the manifest whenever a new
  URL shape ships.

---

## Windows app (Windows 10/11 — 6th platform, Decision 046)

**Stack**: **Avalonia 12** + **FluentAvaloniaUI 3** + **.NET 10** (C#),
`CommunityToolkit.Mvvm` for MVVM, LibVLCSharp for AV (Wave B),
QRCoder + `System.Security.Cryptography.ProtectedData` (DPAPI). No
XAML-Islands, no WinUI, no WPF — **Avalonia-only**, because it renders
real Skia pixels headlessly (that is what makes the $0 CI-only pipeline
real — Decision 045). Ships to the Microsoft Store as an **MSIX**;
Microsoft re-signs, so there is no signing cert to manage.

**Why Avalonia and not WinUI**: the whole platform rides one hard
constraint — **there is no free Windows VM and this dev box is an arm64
Mac** (Decision 045). `Avalonia.Headless` with `UseSkia()` renders the
real UI to PNG in-process on any OS, so the app is observable from the
Mac and gated on `windows-latest` CI. WinUI cannot do this.

**Project structure** (`windows/`, a sibling module — different
toolchain, like `android/`):

```
windows/
├── Tidbits.slnx                    ← solution
├── Tidbits.Core/                   ← platform-agnostic C# PORT of the shared logic
│   ├── Models/                       (Question, Answered, Closest/Match/Enum specs)
│   ├── Networking/                   (FirebaseRtdb, QuickMatch(Client), Live*, DeepLink)
│   └── Store/                        (GameData, GameSettings, Records, Presets, Identity)
├── Tidbits.App/                    ← Avalonia UI (#if not needed — Windows-only module)
│   ├── App.axaml                     (the 6-level type ramp + Border.card/Button styles)
│   ├── Views/  ViewModels/  Services/
│   ├── AppxManifest.xml              (Store identity — case-sensitive; see submission doc)
│   └── app.manifest                  (Win32 app manifest)
├── Tidbits.HeadlessTests/          ← xUnit + Avalonia.Headless (render + input + unit)
└── artifacts/  publish/            ← rendered PNGs / build output
```

`Tidbits.Core` is a **hand-port of the shared game logic to C#** — the
6th mirror alongside Swift Core / Kotlin / JS. Determinism-critical
pieces (daily pick, season/venue keys, wire types) must pass golden
vectors against the other stacks (byte-compatible, so a Windows player
matches a phone/web player on the shared Firebase `live/{code}` +
`queue/mixed` plane).

**Run / verify** (the loop is CI, not a local desktop):
- **Iterate on the Mac head** for speed: `cd windows && dotnet test`
  (renders real pixels via headless Skia; NOT the ship target).
- **Gate on Windows**: `gh workflow run windows-repl.yml` →
  `gh run download <id>` → `Read` the PNGs (~2–4 min). "Renders on the
  Mac" is never "correct on Windows."
- **Refresh visual baselines** (captured ON Windows, enforced only
  there): `gh workflow run windows-repl.yml -f update_baselines=true`,
  then commit the artifact.

**Critical conventions** (from the buildout — depth in
`docs/WINDOWS-PLAYBOOK.md` + the `windows-*` memories):
- **FluentAvalonia components first** — `NavigationView` (the shell),
  `FAContentDialog` (modals/confirms), `SettingsExpander`, before any
  custom control. The shell is a `FANavigationView` with all Mac tabs
  (Play · Records · Leaderboard · Create · Live + Settings).
- **MVVM via `CommunityToolkit.Mvvm`** — `[ObservableProperty]` /
  `[RelayCommand]`; Views are parameterless + bind `DataContext` (a
  ctor param trips `AVLN3001`).
- **Compiled bindings on** (`AvaloniaUseCompiledBindingsByDefault`) —
  `x:DataType` on every view; a binding typo is a build error, not a
  silent runtime blank.
- **The 6-level type ramp + `Border.card` live once in `App.axaml`**
  (`view-heading`/`section-header`/`body-strong`/`body`/`caption`/
  `tabular`; the card owns its elevation shadow) — WINDOWS-DESIGN §5.
- **All network calls through the shared `FirebaseRtdb`** (REST + SSE,
  anon auth) — never a raw `HttpClient` from a view/VM. It carries the
  ETag CAS primitive (`GetWithEtag`/`CasPut`) for the atomic
  quick-match queue-claim.
- **Secrets are DPAPI-protected** (`ProtectedData`, CurrentUser +
  entropy) — never cleartext on disk. The Firebase refresh token was a
  real cleartext-exposure bug this caught.
- **Structure Windows-only work so BEHAVIOUR is a pure function and the
  platform call is a thin Windows-guarded edge** — `Win32HostInterop`
  (taskbar progress + hotkeys), `VideoFrameSink` (raw BGRA pointer, no
  LibVLC). This is what keeps it unit-testable off Windows.
- **`CopyPixels` returns each bitmap's NATIVE format** — a captured
  frame is RGBA, a PNG-decoded file is BGRA. Normalize through one
  decode path before comparing, or the visual gate reports false drift
  (Decision 045).
- **LibVLC natives MUST be RID-conditioned** in the csproj — referencing
  `VideoLAN.LibVLC.Mac` + `.Windows` unconditionally shipped a 42MB
  macOS dylib + the 99MB win-x86 tree into the win-x64 MSIX (half of
  211MB). `TrimWindowsPublishBloat` also strips win-x86 + native pdbs.
- **A platform TFM goes in its OWN library, never on `Tidbits.App`** (Decision 056).
  `Tidbits.Windows` is the only project on `net10.0-windows10.0.x`, because that TFM
  turns on MSBuild's Appx/PRI indexing over `@(Content)` — which `Tidbits.App` has —
  and every publish then dies with `MSB4062 ExpandPriContent`, a task that ships with
  Visual Studio and not the dotnet CLI. Keep that library **content-free**, load it
  with `Assembly.LoadFrom` (a `net10.0` project may not reference `net10.0-windows`),
  and let absence degrade to the inert implementation. `EnableWindowsTargeting=true`
  keeps it compiling on the Mac head.
- **`PublishSingleFile` is incompatible with MSIX** — `windows-store.yml`
  publishes multi-file; `windows-build.yml` keeps single-file for the
  direct-download `.exe`. Don't unify them.
- **Version bump on every ship** — `<Version>` in `Tidbits.App.csproj`,
  tied to `AppVersion.xcconfig` by `tools/stamp_msix_version.py` (which
  stamps + checks BOTH the csproj and the MSIX manifest). The Store
  reserves the 4th version segment, so two builds of the same
  MARKETING_VERSION are indistinguishable — bump every time.

**Ship to the Microsoft Store (CLI)** — full runbook in
`docs/WINDOWS-STORE-SUBMISSION.md`. Same shape as Apple/Play: a one-time
manual bootstrap (DONE — Store ID `9NRKS9LDRCWC`, Entra app + Manager
role, 4 secrets set, first submission in certification), then every ship
is a command:

```bash
vim AppVersion.xcconfig && python3 tools/stamp_msix_version.py  # bump first
gh workflow run windows-store.yml                               # package only
gh workflow run windows-store.yml -f submit=true                # + draft
gh workflow run windows-store.yml -f submit=true -f commit=true # + publish
```

Two Store gotchas that are NOT in any checklist (both re-appear on a
fresh product): the **Submission Options** page has a REQUIRED
`runFullTrust` justification (auto-declared for any packaged desktop
app; 500-char cap), and the red **"access policies document is not
present in the config set"** banner is an Xbox-Live-config blocker
(product type = Game) — cleared by **Xbox services → bottom → Test**
(publishes to the private sandbox), not by any submission section.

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

**The memory ratchet.** This project has an auto-memory directory
at `~/.claude/projects/<repo>/memory/`. Use it. When the user
**corrects an approach** ("don't do X"), save it as a feedback
memory with a `**Why:**` line. When the user **validates a
non-obvious choice** ("yes, exactly that"), save it too — quiet
confirmations matter as much as corrections. When the user shares
**project state**, save as a project memory with the date. The
MEMORY.md index in that directory is your at-a-glance map.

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
