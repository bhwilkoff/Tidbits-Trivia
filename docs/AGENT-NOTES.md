# Agent notes: platform rules for Tidbits Trivia

`AGENTS.md` stays under 24,000 bytes because Antigravity cuts any rule
file there, so this app's Apple, Android, and Windows rules live here,
moved word for word from the old `CLAUDE.md`. Read a platform's section
BEFORE touching that platform. Each section opens with that platform's
skill triggers, then its rules.

## Apple apps (iOS / iPadOS / macOS / tvOS) — one universal target

Skill triggers:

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

## Android app

Skill triggers:

- **Android**: `android-production-gotchas` FIRST (data-version
  keying, the contradictory-WHERE empty-grid class, deep-link inbox,
  swap ritual). For framework depth, install the Android skill stack
  into `~/.claude/` (see README.md → "Adding the Android skill
  stack"), then `chrisbanes:<name>`, `rcosteira79:<name>`, etc.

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

## Windows app (Windows 10/11 — 6th platform, Decision 046)

Skill triggers:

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
