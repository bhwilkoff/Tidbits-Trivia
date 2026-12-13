# Windows 10/11 — Tidbits Trivia Design Doc (BINDING)

**Status:** BINDING spec for the sixth platform. **Amended 2026-12-12**
(modernization, Decision 068): §2.1, §2.4, §3.2, §3.5, §5.1, §5.2, §5.2a, §5.5 and
the new §5.9–§5.12 (dark mode, Text size, window sizes and columns, no
truncation) — the original line below about the app not being built is history (research complete
2026-07-05, see `WINDOWS-RESEARCH.md`; verdict: GO at ~$0). The app
is **not built yet** — this doc governs the build. Cite rule numbers
in proposals/commits ("per WINDOWS-DESIGN §6.2"), and **fix the doc
first** when it conflicts with a feature. Companion: `WINDOWS-
PLAYBOOK.md` (the build/test/ship pipeline + first-class-Windows how-to).

**Stack (settled by research):** Avalonia UI **v12** (.NET 9, C#, XAML,
MIT) + **FluentAvalonia** for WinUI-accurate Win11 controls. Rendered
with Skia (own controls, not WinUI peers) — which is exactly why it
**cross-builds from macOS**. Persistence: SQLite (via `sqlite-net` or
EF Core) — the SwiftData/Room analog. Shared backend: the existing
**Firebase RTDB `live/{code}` data plane**, consumed by a **C# client
twin** of `firebase.js` / the Swift `FirebaseRTDB`.

> Windows earns its place because Tidbits' marquee is **Tidbits Live**
> — a lean-back, big-screen, host-run experience, and Windows laptops
> + projectors are the dominant pub/venue hardware. This is a
> **host-first** platform. (Consumer game rides along; parity, native
> idiom.)

---

## §0 — Architecture blockers (read FIRST; the compile/structure traps)

0.1 **Core is a C# port, not shared Swift.** ~60–70% of the app is
platform-agnostic logic (models, RTDB REST client, wire types,
game/queue/scoring/Elo, the Live host session, the corpus consumer).
It is **re-implemented in C#** in a `Tidbits.Core` class library — the
same relationship Android (Kotlin) and web (JS) have to the contract.
**No Swift is shared or bridged.** The contract (`DATA-CONTRACT.md`,
the RTDB room schema, wire types) is the source of truth both sides
conform to. Golden-vector tests (mirror `run_golden.sh`) keep the C#
wire types byte-compatible with the Apple/Kotlin/JS twins.

0.2 **The Win32 interop seam is the `#if os()` analog.** Mica-via-DWM,
taskbar `ITaskbarList3`, global `RegisterHotKey`, and the
`WM_NCHITTEST`→`HTMAXBUTTON` snap fix all need the HWND
(`TopLevel.TryGetPlatformHandle()`). Put ALL of it behind ONE
`Win32HostInterop` helper in a Windows-guarded file
(`OperatingSystem.IsWindows()` guards + a `net9.0-windows` TFM path).
`Tidbits.Core` NEVER references it — Core stays OS-agnostic so it
compiles for the headless test host and the macOS dev head.

0.3 **JIT self-contained publish, NOT Native AOT.** `dotnet publish -r
win-x64 --self-contained` cross-builds from Apple Silicon; **Native
AOT does not cross-OS** and would force a Windows build box. Keep AOT
out of the default pipeline (a CI-only experiment at most).

0.4 **Package identity is required for the good parts.** Toasts, jump
lists, startup task, and `tidbitstrivia://` protocol activation all
need MSIX/sparse-package identity or they throw `NO_PACKAGE`. Ship a
**sparse package** for sideload + a **full MSIX** for the Store (same
identity → identical behavior). An unpackaged raw `.exe` is dev-only.

0.5 **Develop against the Avalonia macOS head; verify via headless PNG
+ Windows CI.** Avalonia runs natively on this Mac — iterate the UI
there. Gate "done" on a `Avalonia.Headless` PNG (`Read` it) AND a
`windows-latest` CI run. "Compiles" and "renders on the Mac head" are
not "correct on Windows" (Mica/chrome/snap are Win-only — §6, §8).

---

## §1 — What Windows is

1.1 A **host/emcee cockpit + consumer game**, in ONE Avalonia app,
Fluent-themed for Windows 11 (graceful on Windows 10). Host mode is
the reason the platform exists; the consumer game is parity.

1.2 **Design principles (identical to the sibling platforms; idioms
diverge):** density from removing chrome; six-level type ramp; brand
coral `#FF5C5C` for CTAs (the template's `#FF5C35` retired 2026-12-12, D5);
learning-first (every question a door). The
**inversions** vs the Mac: pointer + **keyboard-first** (Windows users
run the show from the keyboard), Alt-mnemonic menu bar, taskbar/tray
presence, system light/dark + accent, Mica materials.

1.3 **First-class, not a port (the bar):** if a Windows user would say
"this is clearly a cross-platform port," it fails §8.2. The tells of
first-class: Mica window base, real Win11 caption, projector on a
second monitor with hot-plug survival, taskbar progress = the round
timer, global hotkeys, toast notifications, snap-layout participation,
remembered per-monitor geometry.

---

## §2 — The shell (window model)

2.1 **Consumer shell = FluentAvalonia `NavigationView`** (the WinUI
idiom): a left nav pane (Play · Records · Leaderboard · Create · Tidbits Live)
that collapses as the window narrows. NOT the macOS `NavigationSplitView`
reused, NOT a tab bar. One content frame. **`PaneDisplayMode="Auto"`**, with
`CompactModeThresholdWidth="560"`: expanded from 1008 px, an icon rail below
it (every item carries an `IconSource`, or the rail is a column of blanks).
The default threshold (641) put a 640 px window — the minimum — into Minimal
mode, where FluentAvalonia 3 drew the closed pane OVER the content's left edge
(measured 2026-12-12: "Play" rendered as "lay"). Until 2026-12-12 the pane was
pinned `Left`, so it never collapsed at all.

2.2 **Settings is a NavigationView footer item** (gear), opening a
Settings page — the Windows idiom (there is no macOS `⌘,` Settings
scene). Sign-in lives here AND as a Records banner (mirror the macOS
R-REC fix). Windows has no crash analog, but **do** verify sign-in is
reachable in ≤2 clicks from launch.

2.3 **Host mode REPLACES the window content** (like macOS "game
replaces window root"): starting/joining a Live night swaps the shell
for the cockpit — never an overlay over the nav (its chrome bleeds).
The projector is a SEPARATE top-level window (§6.3).

2.4 **Window chrome:** the frame follows the APP's resolved theme, not just
Windows': Avalonia hands `Application.RequestedThemeVariant` to the Win32 frame,
so Settings > Appearance = Dark gives a dark caption on a light-mode PC (§5.9).
`TransparencyLevelHint="Mica,AcrylicBlur,None"` stays a hint only: the content
canvas, menu bar and nav pane are the opaque warm token surfaces (`TidbitsBg`,
`TidbitsBgDeep`), because the die-cut sticker needs its paper and Mica's grey
tint is not it. (It never actually showed: the window background was always
opaque, see WINDOWS-PARITY 0.3.) Extending into the title bar is not done.
**Verify on the pinned build** (§0.5, §8.5).

---

## §3 — Consumer game (parity, keyboard-first)

3.1 **The game replaces the shell content** while playing (Esc / a Quit
affordance returns). ONE game engine (the C# Core port) — never a
second engine (§7.5).

3.2 **Keyboard-first:** number keys (top row or keypad) pick MCQ options,
Enter continues (Next on a reveal, Start on a round intro), arrows where a
slider/stepper applies — mirrors the tvOS/macOS keyboard maps. A digit typed
into an answer box stays text. Esc does NOT quit a game in progress (one stray
key would throw a round away); Done and the menu do. Every interactive control
is Tab-reachable with a visible focus ring: FluentAvalonia's, recoloured to the
`blueText` token (`#2049E8` light, `#93AAFF` dark) so it reads on cream,
charcoal and every pop. Revealed answers leave the tab order. (Number keys were
specified here from the start and only built 2026-12-12.)

3.3 **Picture rounds** route through ONE image helper (decoded cache +
capped `HttpClient`), never bare per-frame network image controls —
the Windows analog of the macOS `ImagePipeline` rule. Decode to a
consistent color space (avoid the grayscale-as-white-box class).

3.5 **Relaxed timer** (Decision 065, the WEB-DESIGN §9.5 rule): Settings >
Relaxed timer, off by default (`RelaxedTimer` in `settings.json`, the
`tidbits.relaxedTimer` twin). On, `GameEngine.ClockScale` doubles each
per-question clock, and only where nobody else shares it: `GameData.NewEngine
(soloClock: false)` for CPU, online and duel matches and the Live rehearsal; the
engine itself refuses the Daily, a global clock (Time Attack) and a host-paced
night. Scoring never changes: every `Scoring.Points` call measures speed against
the mode's standard `PerQuestionSeconds`, so the extra time earns no points.

3.4 **Results = a scrollable recap** (score, accuracy, streak, "tidbits
to remember"), Fluent cards; the primary action (Play again) is a
single accent button, not a stretched full-width control (Windows
buttons size to content — the `CompactButtonStyle` lesson from macOS).

---

## §4 — Records (dashboard, not a ledger)

4.1 **R-REC-1 holds on Windows:** Records is a **dashboard** — streak +
lifetime → **recent games bounded to 3 + "See all"** → your knowledge
→ calibration → personal bests → facts to review. "See all" is a light
Fluent `DataGrid`/list, **never** a wall of cards. Do not port an
inline-dump. (Same rule as iOS §5.3–5.6 / macOS §4.1.)

4.2 **Sign-in banner when signed out** (mirrors the macOS Records fix)
— "Sign in to sync your records," routing to Settings sign-in.

---

## §5 — Design system (Fluent, brand-forward)

5.1 **Shared tokens, Windows expression.** `App.axaml` is THE token file: a
`ResourceDictionary.ThemeDictionaries` with a `Light` and a `Dark` dictionary
holding the DARK-MODE-DESIGN §4 neutrals (`TidbitsBg`, `TidbitsBgDeep`,
`TidbitsSurface`, `TidbitsSurfaceRaised`, `TidbitsInk`, `TidbitsInkSoft`,
`TidbitsBorder`, `TidbitsShadow`, `TidbitsHairline`, `TidbitsOnInk`, the tints,
the `Tidbits*Text` pop-as-text set, the `TidbitsSlab` `BoxShadows`), plus
theme-independent pop fills (`BrandCoral #FF5C5C`, `BrandBlue #2D5BFF`,
`BrandGrape #7C4DEF`, `BrandYellow`, `BrandMint`, `BrandPink`, `BrandTeal`,
`BrandOrange`), `InkFixed`, `OnDeepPop` and `QrPlate`/`QrModule`. XAML reaches
them with `{DynamicResource}`; C# with `Services/Tok.cs` (`.Fg(key)`,
`.Back(key)`, `.Edge(key)`, `.Fill(key)`), which BINDS the resource so a theme
switch recolours code-built views live. **No hex, `Colors.White` or
`Brushes.White` anywhere else** — `ModernizationTests.No_colour_literal_outside_
the_token_file` fails the build on one, with a negative control, and names the
few allowed survivors (a JPEG matte, the host's brand-hex field). The token file
also re-points FluentAvalonia's own brushes (`TextFillColorPrimaryBrush`,
`NavigationViewContentBackground`, `CardBackgroundFillColorDefaultBrush`,
`ContentDialogBackground`, the focus-stroke brushes) at the same tokens, so
Fluent chrome sits on the same paper as our cards. Brand drives CTAs/active
states; the system accent is not used for chrome either (it washes out, §5.5).

5.2 **The `chunkyCard` analog is the die-cut sticker** (DARK-MODE-DESIGN
§3.1), four `Border` classes in `App.axaml`: `card` (surface fill, 2.5px
`TidbitsBorder` edge, a hard 4px `TidbitsSlab` offset — ink edge on paper, cream
edge on charcoal, the slab dark in both), `row` (a ledger row: no slab, a 1.5px
hairline — the "light list" rule), `plate` (the recessed `bgDeep` plate: reveal
card, picture frame, tally track) and `pop` (a pop-filled hero with the edge and
slab). The card owns its slab and its 4px slab margin — never hand-add shadow
padding at a call site (macOS §7.9). Answer options are `Button.option` (the
same edge, no slab); revealed answers `Button.correct` / `Button.wrong` (mint /
coral, ink text, full strength, a ✓ or × glyph). Until 2026-12-12 `Border.card`
was a soft Fluent card (1px stroke, blur shadow): this rule was never met.

5.2a **A pop card is a light island.** Content on a yellow, mint, coral, pink
or teal fill resolves the LIGHT tokens: wrap it in `Tok.Light(content)` (C#) or
`<ThemeVariantScope RequestedThemeVariant="Light" TextElement.Foreground=
"{DynamicResource TidbitsInk}">` (XAML). The `Foreground` binding is not
optional: a variant scope changes which resources resolve below it, but
`Foreground` is an INHERITED value already resolved above it (cream, in dark),
so the first build drew the Daily card's text cream on yellow (1.2:1). Text ON a
pop is `Tok.OnPop(fill)` (ink on coral/yellow/mint/pink/teal, white on
blue/grape); a hero TITLE is `Tok.OnPopTitle` (white also stays on coral, D4); a
pop AS text is its `Tidbits*Text` token.

5.3 **Typography = the same six levels** (L1 page title → L6 tabular),
mapped to Fluent type ramp / explicit sizes. Big-screen/projector text
sizes by **viewport fraction + min scale**, never fixed pt (the macOS
scale-to-fit fix — a projector at 100% vs a 150% laptop makes fixed pt
wrong).

5.4 **Buttons size to content** (Fluent default). A full-width button
is ONLY a genuine single primary CTA below content — never a control
sitting next to another control in a row (the exact macOS "malformed
button" class; do not reintroduce it).

---

## §6 — Tidbits Live (the marquee — host cockpit + projector + join)

6.1 **Same backend, C# client.** The cockpit publishes `LiveRoom.Pub`
to RTDB `live/{code}`; phone/web/other-platform joiners render it —
byte-identical wire types (§0.1). Full parity with the macOS host:
rounds/questions, reveal, scoring, answer distribution, hold/break,
skip/jump, tie-break, CSV export, standings, the premium waves
(A authoring, B AV/show, C submission/scoring, D venue, E standings).

6.2 **The cockpit** (host laptop): a keyboard-run control surface.
Space=reveal, ←/→=prev/next, digits=jump, Esc=big-screen hold; an
Alt-mnemonic menu bar (File/Event/Show/View/Help — built: `MainWindow.axaml`'s
`AppMenu`, the Mac's §B2 twin, every cockpit verb reachable from it); **taskbar progress =
the round timer / teams-answered** so a host with the cockpit
minimized still sees state; **global hotkeys** (`RegisterHotKey`) so
Reveal/Next fire even when the projector or a slideshow has focus.
Buttons size to content (§5.4).

6.3 **The projector (big-screen) = a SEPARATE chromeless top-level
window** on the second monitor: pick the non-primary `Screen`, set
`Position = screen.Bounds.Position` THEN `WindowState.FullScreen`,
`SystemDecorations="None"`, blank cursor. **MUST survive hot-plug** —
projectors connect/disconnect mid-night; on display change, re-query
`Screens` and fall back to the primary (or a "no projector" slide),
never vanish off-screen. Remember the chosen monitor. All big-screen
text scales by viewport fraction (§5.3).

5.5 **The brand CTA is PINNED; an accent button never sits on an accent
surface.** FluentAvalonia derives a lighter accent for the dark theme, so a
`Classes="accent"` button washes out to salmon-with-black-text while any
hard-coded coral beside it stays saturated — two adjacent CTAs disagreeing.
`Button.accent` pins `BrandCoral` with an **ink** label (`InkFixed`) and the
die-cut edge in both themes: white on coral is 3.03:1 (D4), ink is 5.9:1, so
hover goes LIGHTER (`#FF7A7A`), not darker. `Button.grape` is `#7C4DEF` + white,
`Button.teal` (JOIN A GAME) teal + ink, `Button.ink` the neutral primary (Next:
ink in light, cream in dark), `Button.link` a text command in `blueText` (never
coral as text: 2.74:1 on cream). And on a
coral surface the accent button is invisible — use the inverse treatment (white
chip, coral label), as the Daily hero row does. This applies to EVERY accent
surface, not just buttons — a switched-on `ToggleSwitch` washed out the same
way until it was pinned too.

5.9 **Dark mode, the Appearance setting and the Big Screen theme**
(DARK-MODE-DESIGN, Direction A, Decision 064). Settings > Appearance is the
FIRST row: a `ComboBox` System / Light / Dark (`Appearance` in `settings.json`,
default System), applied at once through `Application.RequestedThemeVariant`
before the first window and on every change, no restart; a game in progress
survives the switch. `TIDBITS_APPEARANCE=light|dark` forces one launch without
writing the setting. The projector (§6.3) takes the HOST's Big Screen theme,
not the laptop's: `ProjectorTheme` (default Dark), switched from the cockpit's
**Screen** command ("Dark big screen" / "Light big screen"), applied to a
`ThemeVariantScope` inside `ProjectorView` and to the projector window's frame;
`TIDBITS_PROJECTOR_THEME` overrides it for one launch. The join and lead QR codes
stay black on a white plate in every theme, framed by the die-cut edge. Windows
shares text only (clipboard), so §6's "share images always light" has nothing to
apply to. A high-contrast Windows theme overrides all of this, by design.

5.10 **Text follows Windows' Text size** (Settings > Accessibility > Text size,
100%–225%). The ramp is a set of `Fs11`…`Fs60` resources; `Services/TextScale.cs`
rewrites them from one factor at startup and whenever Windows raises
`TextScaleFactorChanged`, so every size bound to the ramp grows live. XAML uses
`FontSize="{DynamicResource Fs13}"`; C# uses `[TextScale.BaseSizeProperty] = 13d`
in an initializer (or `.Size(13)`), which binds the same resource — a bare
`FontSize = 13` is fixed text and does not scale. FluentAvalonia's own sizes
(`ControlContentThemeFontSize`, the InfoBar and caption sizes, a Settings row's
description) are rewritten with it. Body text (≤18) scales by the full factor;
display text grows by the same ABSOLUTE amount an 18 pt line does, so a 34 pt
title still outranks body text at 225% without swallowing a narrow window.
`UISettings.TextScaleFactor` needs the WinRT TFM, so it lives in
`Tidbits.Windows.WindowsTextScale` behind `ITextScaleSource`, loaded with
`Assembly.LoadFrom` (Decision 056); absent (the Mac head, the tests, the
direct-download .exe, which does not carry Tidbits.Windows.dll) it is 100%.
`TIDBITS_TEXT_SCALE=1.5` (or `150%`) renders any factor headlessly or on the box.
**Containers grow with their text:** a text-holding box takes `MinWidth` /
`MinHeight`, never a fixed size; a row of peers is a `WrapPanel`; a label beside
a value is a `Grid` with `*` and `Auto`, never a horizontal `StackPanel` (which
hands its children infinite width, so nothing in it can wrap); a label column is
never a fixed pixel width (Records' 140 px domain column, the 28 px rank column).
The projector is exempt: it sizes by viewport fraction (§5.3).

5.11 **Window sizes and columns.** Minimum window 640 × 560 (a third of a
1920-wide display, so Windows Snap thirds work); nothing is clipped there, at
100% or 200% text. Screens with two natural halves use `Controls/ColumnsPanel`:
children in reading order, `ColumnsPanel.Column="1"` for the right-hand column,
and the split is decided at MEASURE time against `SplitWidth × Text size` (the
web's `45rem` idea), so a resize or a snap moves the same controls and never
rebuilds them — a half-typed answer and the clock survive. Home (play now |
everything else), the question (prompt | answers, reveal, Next), Records (streak
and games | knowledge, badges, bests, review) and Results (scorecard, stats,
actions | what to remember). Single column below the split; content is centred
under a max width either way (§5.7).

5.12 **Nothing truncates; everything is reachable.** Link Wall tiles wrap
between whole words and the board drops from four columns to three, two or one
when its longest word will not fit (`Controls/WordFitGrid`, measured against the
tile's real font); expedition and stage titles wrap. Answer options wrap. A
`TextTrimming` ellipsis is allowed only on a deliberately one-line cockpit cue,
never on a title, a tile, an answer or anything on the projector.
`ModernizationSnapshots` asserts no clipped text on every core surface in both
themes at 100% and 200%, wide and narrow. Every icon-only control carries an
`AutomationProperties.Name` (and a tooltip where a pointer user needs it); state
shown by colour also says it in words to a screen reader (a revealed answer is
"Correct answer: Mars" / "Your answer, wrong: Venus").

5.6 **Settings is `FASettingsExpander` rows**, not bold `TextBlock` headers over
`StackPanel`s — Header + Description + a Footer control per row is the Windows 11
Settings shape. Status messages use `FAInfoBar`. Any row carrying an ACCOUNT
affordance ships `IsExpanded="True"`: sign-in hidden behind a chevron reads as
"this app has no account", which is exactly what the iPhone got wrong.
(FluentAvalonia 3 prefixes these `FA…`; the unprefixed WinUI names do not resolve.)

5.8 **A Windows surface is COMPOSED, not enumerated — the Fluent form of the
macOS §5.7 rule.** Owner, 2026-09-08, about the Mac and Windows Live screens:
*"a mix of default icons without any design, text buttons, and hardly any design
sensibility at all… screens that are not well proportioned and seem to simply be
lists of features and things you can do."* The Windows answer is NOT the Mac's
sticker language — it is Fluent used properly:

- **Commands live in a `CommandBar`**, not in rows of identical `Button`s. The
  four or five a host actually presses are primary commands with labelled icons;
  everything else goes in the `⋯` overflow. Measured 2026-09-08: the cockpit had
  **19 identical default buttons in three rows**, one of them accented.
- **Hierarchy by role, not a flat wall.** Transport, room settings and one-off
  admin are three groups; a `CommandBar` separator or a flyout, never one row.
- **The hero is the CONTENT.** On the cockpit the question is the largest thing
  on screen. The join code was the loudest element and the question was smaller
  than it — the host reads the question aloud, not the code.
- **Proportion.** No thin strip of standings beside acres of empty middle; give
  each column a share that matches what it holds.
- **Icons are `FASymbolIcon`** (§5.6/W3/W21/W22), never text glyphs or emoji.

5.7 **The content column is CENTRED under a max width, never pinned left.**
Every page's root panel caps its measure (Join 560, Create 620, Play 760, Live
900 — long lines are unreadable) and then sits `HorizontalAlignment="Center"`,
which is what Windows Settings and the Store do. `"Left"` was the original
shape on all four pages: at a 1900-wide window the Live page filled 47% and
jammed against the left edge, which reads as an unfinished port. Widening the
cap is NOT the fix and does not close this rule — a wider column pinned left is
still pinned left. The one exception is a page whose content is genuinely a
full-bleed surface (the projector), which stretches instead.

6.3c **The slide adapts; nothing is ever laid over anything** (the Windows
form of macOS-DESIGN A8.9/A8.10, 2026-09-09). The question screen is one
1280x720 design canvas in a `Viewbox` — header · a middle column in a
`StretchDirection="DownOnly"` Viewbox (chrome + countdown row, prompt, picture,
options with live vote bars, answer, story) · a bottom band (team STRIP as a
`WrapPanel` of chips + a horizontal scan-to-join card) · the sponsor line —
every element IN the flow. Every element except the question and its answer is
a switch (`ProjectorElements`, the same ids as the Mac) reached from the
cockpit's **Screen** command; a hidden element takes no space and a sparse slide
gives the prompt the room. No `MaxLines` on the big screen — a line limit drops
the LAST line with no ellipsis; the Viewbox scales instead. Full screen is
first-class: **Screen → Full screen / Full screen on <display>**, F11 and a
double-click on the slide, Esc to leave (6.3a still holds for the automatic
placement). Gate: `ProjectorAdaptiveSnapshot` renders question + reveal at
1280x720 and 1920x1080, all-on and all-off, and asserts no two text blocks
intersect and no text block is clipped. (Owner: "literally everything overlaps
on the projector … the projector graphics would adapt based upon which of the
features you have turned on … capable of going full screen on both windows and
mac.")

6.3a **The projector must never hijack the only display.** Auto-
fullscreen is correct ONLY when a non-primary `Screen` exists. With a
single monitor, open a normal **decorated, resizable** window the host
can drag onto the projector themselves — a chromeless fullscreen
window on the primary display covers the cockpit with no title bar,
no taskbar entry, and no way out. Always `ShowInTaskbar`, and always
bind **Esc to leave fullscreen** so the big screen is never a trap.

6.3b **Cockpit control rows WRAP.** The transport (back/reveal/next/
skip/lock) and night-management (tie-break/merge/export/print/
projector/end) groups are a dozen buttons; in a non-wrapping
`StackPanel` they clip or collide the moment the window is anything
but maximised. Use `WrapPanel` per group so they reflow onto another
line. A control the host cannot reach mid-night is a broken night.

6.4 **Join** is unchanged for players (phones hit
`tidbitstrivia.com/live/CODE`); the cockpit shows the join QR + code.
Windows also **registers `tidbitstrivia://` + the https join link** so
a shared link opens the Windows app into a **deep-link inbox** (never
mutate the router directly — the cross-platform inbox rule).

6.0 **Trivia Night and Tidbits Live are TWO PRODUCTS** — the mirror of
macOS-DESIGN §A0.4, and Windows needs it MORE, because the two are currently
combined on one Live page (presets and the custom-event builder sit together, so
"host a quick night" and "run a pub quiz" look like one feature with two sizes).

Trivia Night is for everyone and hosts from ANY device; Tidbits Live is the
desktop-only emcee rig. Joining a night is always Trivia Night: the join
affordance belongs with Play, not on the Live page — and it is the SECOND thing
on Play (R-JOIN-1, iOS-DESIGN §5.1b): a full-width "JOIN A GAME" button under
Surprise/Customize, never a row under the night presets. Each entry point says which
it is in the user's terms — "Host a trivia night from any device" vs "Run pub
trivia from this PC".

6.6 **Every round opens to a question list; every question opens to an
editor** — the mirror of macOS-DESIGN §A2.4. Prompt, the four options with the
correct one picked, category, difficulty, explanation, accepted free-text
answers, and the format payload (numeric / ordering / matching / enumeration /
picture URL / attached clip). "Add question" hand-authors one in the same
editor; reorder, duplicate and delete are per-question. Windows idiom: a
`FAContentDialog` editor over the builder, `ListBox` rows with a `CommandBar`.
A generated round the host cannot fix question-by-question is a generator, not
an authoring tool.

6.7 **An event round-trips as a file** — export/import one self-describing JSON
document (byte-compatible with the macOS export, so a host moves a night between
their Mac and their Windows box), plus CSV import for a question bank. Use the
storage-provider file picker, never a hand-rolled path box.

6.5 **Toasts** (host): "Team 4 joined," "all teams answered — reveal?",
timer expired — via `DesktopNotifications.Avalonia`.

---

## §7 — Anti-patterns (never)

7.1 A resized macOS/iOS layout, or reusing `NavigationSplitView`
instead of the Fluent `NavigationView` (§2.1). 7.2 Host cockpit as an
overlay over the nav instead of replacing window content (§2.3). 7.3
A second game engine or a re-derived RTDB pipeline instead of the C#
Core port + shared contract (§0.1, §3.1). 7.4 Native AOT / any step
that forces a Windows build machine into the default pipeline (§0.3).
7.5 Bare per-frame network image control for picture art (§3.3). 7.6
A Records inline dump instead of the bounded dashboard (§4.1). 7.7
Full-width button next to another control in a row (§5.4). 7.8
Hand-added shadow padding at a card call site (§5.2). 7.9 Fixed-pt
big-screen text (§5.3). 7.10 Projector window that vanishes when the
display is unplugged (§6.3), or goes fullscreen-chromeless on a
single-monitor machine (§6.3a). 7.13 A non-wrapping cockpit control
row (§6.3b). 7.14 A detail pane that stays blank until the user
clicks the nav — the landing surface renders on load, never as a
side effect of `SelectionChanged` (§2.1). 7.11 Win32 interop leaking into
`Tidbits.Core` (§0.2). 7.15 A generated round the host cannot open and edit question-by-question
(§6.6). 7.12 Shipping "done" on the macOS Avalonia head
without a headless PNG + `windows-latest` CI check (§0.5, §8).

---

## §8 — The tests (before any surface ships)

8.1 **Competent-designer test** — rebuildable from a paragraph? 8.2
**Windows-idiom test** — Mica/caption, keyboard+Alt-menus, taskbar/
tray, projector — or is it a ported Mac window? 8.3 **Cross-build
test** — does `dotnet publish -r win-x64 --self-contained` succeed from
the Mac (no AOT, no Windows-only dep pulled into Core)? 8.4 **Parity**
— same verb as the other platforms, native idiom; PARITY.md row
updated. 8.5 **Headless-PNG test** — an `[AvaloniaFact]` renders the
surface to PNG (`Read` it) at cockpit + projector sizes and both theme
variants. 8.6 **Real-Windows test** — `windows-latest` CI builds, runs
the headless capture, and (for Mica/chrome/snap) a desktop screenshot;
artifacts checked. 8.7 **Contract test** — C# wire types pass the
golden vectors against the Apple/Kotlin/JS twins.

---

## Open owner decisions (from research; non-blocking to start)

1. **Distribution:** default is **both** — free Microsoft Store (MSIX,
   auto-signed, no SmartScreen, $0) + Velopack/GitHub Releases
   (unsigned initially). Confirm appetite for the Store MSIX + review.
2. **Signing spend:** default **$0** (unsigned + Store). ~$10/mo Azure
   Artifact Signing is a later optional upgrade for unsigned-free direct
   download — decide when there's an audience.
3. **Scope of first slice:** recommend **host-first** — cockpit +
   projector + join (the marquee, and the reason Windows exists) before
   the consumer game, so the platform proves its unique value early.
