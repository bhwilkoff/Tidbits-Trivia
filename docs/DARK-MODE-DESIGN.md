# Tidbits Trivia: Dark Mode Design (APPROVED)

**Status: APPROVED, 2026-12-12, and binding.** Owner: "Die cut looks great.
Let's do it!" Direction **A**, and the recommendations in §11: D2 to D8 as
written (D4: white hero TITLES stay on coral and grape). D1 is moot, since
Android and Windows are implemented in the same effort.

Owner, 2026-12-12: *"We would actually have to design for dark mode. I'm fine if we do
a full design pass with full research for how to implement it successfully given our
aesthetic in the app."*

Mockups (light vs each direction, same markup, only the token set changes):

| Screen | PNG |
|---|---|
| Home | `docs/design/dark-mode/dark-mode-home.png` |
| Question, answered + revealed | `docs/design/dark-mode/dark-mode-question.png` |
| Records | `docs/design/dark-mode/dark-mode-records.png` |
| Settings sheet with the proposed Appearance control | `docs/design/dark-mode/dark-mode-settings.png` |
| Launch, QR, category chips, pictures, projector | `docs/design/dark-mode/dark-mode-assets.png` |

Source: `docs/design/dark-mode/mockups.html` (`?s=home|question|records|settings|assets`),
re-rendered by `sh docs/design/dark-mode/render.sh`. Contrast numbers come from
`python3 docs/design/dark-mode/contrast.py` (add `--md` for the tables in Appendix A).

---

## §0 Where we are today (measured from the code, 2026-12-12)

The brief said the app is "deliberately light-only." That is true on three of six
platforms. On two it is not, and that is the most urgent thing in this document.

| Platform | How appearance is decided today | What a dark-mode user gets |
|---|---|---|
| iOS / iPadOS | `UIUserInterfaceStyle = Light` in `TidbitsTrivia/Info.plist` (from `project.yml:136`) + `.preferredColorScheme(.light)` at `App/TidbitsTriviaApp.swift:95,117` | Light, always. Correct and consistent. |
| macOS | `.preferredColorScheme(.light)` on every scene (`TidbitsTriviaApp.swift:167`, `MacLiveProjectorSnapshot_macOS.swift:109`), per the `macos-light-appearance-pin` memory | Light, always. |
| tvOS | Same universal `Info.plist` pins **Light**, but every tvOS view draws the dark `TVTheme` itself | A dark app whose SYSTEM pieces (alerts, keyboard, Sign in with Apple sheet) are light. A small mismatch that exists today. |
| iMessage extensions | `UIUserInterfaceStyle: Light` (`project.yml:232,278`), pinned after a white-on-white text field bug | Light. Leave pinned (§9). |
| Web | Nothing. No `color-scheme`, `<meta name="theme-color" content="#FBF3E4">` only | Light. Browsers with forced-dark features (for example Chrome's auto-dark flag, Samsung Internet's dark mode) may algorithmically invert it, which nobody has designed for. |
| **Android** | `AppTheme(darkTheme = isSystemInDarkTheme())` (`ui/theme/Theme.kt:35`) with a real `BrandDarkColors` scheme (`BrandBackground #141210`, `BrandSurface #1E1B18`) | **Already goes dark when the phone is dark** — but the sticker system was never designed for it. `ChunkyCard` draws `BorderStroke(2.5.dp, Ink)` (`AppRoot.kt:3013`), an `#1A1714` border on a `#1E1B18` surface (1.05:1, invisible); 15 `BorderStroke(... Ink)` and 14 `color/tint = Ink` sites draw near-black on near-black; the wrong-answer fill `Color(0xFFF3D1CD)` (`NightHost.kt:276`, `LiveRoom.kt:468`) is a pale pink slab in a dark UI. `accentText()` reads `isSystemInDarkTheme()`, not the resolved theme. |
| **Windows** | `RequestedThemeVariant="Default"` (`App.axaml:6`), i.e. follows the system | **Already goes dark** for Fluent chrome and `Border.card` (`CardBackgroundFillColorDefaultBrush`), while 96 hex literals in 12 `.axaml` files, 94 `Color.Parse`/hex sites in C# and 107 `White`/`Black` literals stay fixed. The projector is a hard-coded dark navy (`#0A0A12`, `ProjectorView.axaml:7`) while the Mac projector is cream. |

**What I could not verify:** I read the Android and Windows code; I did not run either
in dark mode (the brief forbids devices and builds). The Android finding is
mechanical (an `Ink` stroke on a dark surface cannot be visible), but how bad each
screen looks has to be confirmed on the bench. **Owner decision D1** (§11) is whether
to pin both to light now, as a one-line hotfix each, until this design ships.

### Hard-coded colour literals that must become tokens

| Platform | Literal count (outside the token file) | Notes |
|---|---|---|
| Apple (iOS + macOS + Core) | 4 `Color(hex:)` (all tvOS); **~350** `.white`/`.black`/`Color.white` (iOS 162, macOS 165, Core 26); 24 `.white` used as a FILL; 28 `.white` as a foreground; 105 `legibleForeground`/`legibleAccent` calls | `Tidbits.Palette` already centralises ~2,000 references, so the bulk becomes dynamic for free. The work is the `.white` fills (each one is a surface that will stay white in dark) and `legibleForeground`, which compares colours by equality (`self == Palette.yellow`), a comparison that stops being reliable once palette entries are dynamic. |
| tvOS | 4 `Color(hex:)` + 252 `.white/.black` | Untouched by this design: tvOS stays dark-first (§8.4). |
| Web | 38 hex + 9 `rgba()` + 8 `white` in `css/styles.css` outside `:root`; 53 hex literals in `js/app.js`, `js/live.js`, `js/store.js` (category pops, mostly data); 65 inline `style.background/color` writes | `color-mix(... white)` tints (`.stat`, `.scorecard`, `.weakspot-gaps`) must mix with the surface token instead. `#1E9E6A` (correct-text) and `#ffe1e1` (match selection) are untokened. |
| Android | 3 `Color(0x...)` outside `ui/theme`; 15 `BorderStroke(..., Ink)`; 14 `color/tint = Ink`; 140 `Color.White/Black` (102 as fills) | `MaterialTheme.colorScheme` is already used 217 times, mostly `onSurface.copy(alpha=)`, which adapts. |
| Windows | 96 hex in `.axaml`, 94 hex/`Color.Parse` in C#, 107 `White`/`Black` | Two corals coexist: `#FF5C35` (58 uses, the template value, also in CLAUDE.md's token table) and `#FF5C5C` (8 uses, the value every other platform ships). Blue likewise: `#0047FF` vs `#2D5BFF`. |

---

## §1 Research (primary sources; what each one changes for us)

- **Apple HIG, Dark Mode** (https://developer.apple.com/design/human-interface-guidelines/dark-mode, read via its JSON at `developer.apple.com/tutorials/data/design/human-interface-guidelines/dark-mode.json`):
  "Avoid offering an app-specific appearance setting"; people "may think your app is
  broken" if it ignores the system choice. Contrast "no lower than 4.5:1", and for custom
  colours "strive for a contrast ratio of 7:1, especially in small text". iOS uses
  **base** (dimmer, recedes) and **elevated** (brighter, advances) backgrounds for sheets
  and popovers. Colours are not simple inversions ("while many colors are inverted, some
  are not"). "Soften the color of white backgrounds" in images so they don't glow. Test
  with **Increase Contrast** and **Reduce Transparency**. → our §2 principles P1, P3, P6; §6 images; §10 tests.
- **Material Design dark theme**, Material Components for Android docs
  (https://github.com/material-components/material-components-android/blob/master/docs/theming/Dark.md
  and `.../Color.md`): the baseline dark theme uses "dark grey instead of black, which
  increases visibility for shadows"; shadows have "less contrast with the dark background
  colors and will appear to be less visible"; "Material surfaces become lighter ... at
  higher elevations"; elevation overlays "replaced with tonal surface colors"
  (`surfaceContainerLowest…Highest`); `outline` moves from neutral-variant 50 (light) to
  60 (dark). → the central problem is real and documented; the fix is tonal lift + a
  lighter edge, not a darker shadow. (m3.material.io itself is a JS app I could not read.)
- **Android, Dark theme** (https://developer.android.com/develop/ui/views/theming/darktheme):
  recommends an in-app choice of "Light / Dark / System default (the recommended default
  option)"; on API 31+ use `UiModeManager#setApplicationNightMode` "so the system can
  match the theme during the splash screen"; launch screens should not hardcode colours.
  → Android and Apple disagree on the in-app setting (§7).
- **Windows, Color** (https://learn.microsoft.com/en-us/windows/apps/design/style/color)
  and **Theming** (https://learn.microsoft.com/en-us/windows/apps/develop/ui/theming): app
  theme defaults to the user's Windows choice and can be overridden per app; "darker
  colors indicate background surfaces of less importance. Important surfaces are
  highlighted with lighter and brighter colors"; the high-contrast theme overrides any
  requested theme; the accent algorithm derives lighter shades for dark. → same
  lighter-is-higher rule as Apple and Material; Windows already hit the "derived accent
  washes out" trap (WINDOWS-DESIGN §5.5).
- **WCAG 2.2** (https://www.w3.org/TR/WCAG22/): 1.4.3 text 4.5:1, large text 3:1 (large =
  18pt, or 14pt bold); 1.4.6 AAA 7:1; 1.4.11 non-text (component boundaries, states)
  3:1. Relative luminance uses the 0.04045 sRGB threshold (changed from 0.03928 in May
  2021, "no practical effect"). → the script in Appendix A uses exactly this.
- **Web** — MDN `light-dark()` (https://developer.mozilla.org/en-US/docs/Web/CSS/color_value/light-dark):
  needs `color-scheme: light dark` on `:root`; Baseline widely available since May 2024.
  MDN `<meta name="color-scheme">` (https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/color-scheme):
  declares supported schemes; `only light` opts out. I could not confirm from MDN that
  the meta tag prevents a first-paint flash; that is a widely repeated claim I am not
  relying on (§9.1 uses an inline pre-paint attribute instead).
- **Neubrutalist products in dark.** The best primary evidence is **Gumroad**, whose app
  is a thick-border, hard-offset-shadow style and is open source
  (https://github.com/antiwork/gumroad, `app/javascript/stylesheets/_definitions.scss`,
  `app/javascript/components/Button.tsx`). Its dark tokens: canvas `#242423` (not
  black), text `rgb(221 221 221)`, **borders flip to light at 35% alpha**
  (`--border-alpha: 0.35`), and the hover shadow is **pinned to black in both modes**
  because the default "flips to near-white in dark mode ... and renders a strange white
  button shadow. Matching light mode's black keeps the neobrutalist look consistent."
  That is Direction A almost exactly, arrived at independently in production.
  **neobrutalism.dev** (https://github.com/ekmas/neobrutalism-components) currently
  ships no dark tokens (its `globals.css` has only `:root`), so I could not use it.
  A search summary claimed some neobrutalist themes use white shadows and others avoid
  pure-black canvases "because borders and box-shadows are that color"; I could not
  trace those claims to a primary page, so they carry no weight here. NN/g's
  neobrutalism article (https://www.nngroup.com/articles/neobrutalism/) warns "bold
  colors must meet text-contrast standards" and does not discuss dark mode.
- **Our own prior art: tvOS `TVTheme`** (`tvOS/ContentView_tvOS.swift:17`): bg `#0E0C0B`,
  panel `#1C1916`, `panelFocused #2E2823` ("the ONLY lighter surface"), text white, soft
  `#B9AE9F`. It solved dark by **dropping the sticker entirely** and letting focus be the
  chrome. That is right at ten feet and wrong on a phone, where nothing is focused and
  the sticker IS the identity. We keep its lessons (warm not cool blacks, a single
  lighter step for "raised", soft text around `#B9AE9F`) and not its abandonment of the
  border.

---

## §2 Principles (binding once approved)

**P1. Follow the system by default.** Every platform's default is "System". (Decision D2
covers whether an in-app override exists.)

**P2. Dark mode is a second design of the same sticker book, not an inversion.** The
sticker identity is three things: a thick edge, a hard offset slab, and saturated pops
on paper. Each must survive. A direction that loses any of the three is a different app.

**P3. Lighter means higher.** All three OS vendors agree (Apple elevated backgrounds,
Material tonal surfaces, Fluent "important surfaces are lighter"). In dark: recessed
plates are darkest, the canvas is next, cards lift above it, sheets lift above cards.
Never make a card darker than the page it sits on.

**P4. Never pure black, never pure white.** The canvas is a warm charcoal, so a dark
slab still reads beneath a card (Material: grey "increases visibility for shadows").
Text is warm cream, not `#FFFFFF`, to cut halation on OLED.

**P5. Pops keep their hue and their fill; only the text on them and the text OF them
changes.** A coral card is coral in both modes (brand recognition, same category
colours on every platform). What changes: the foreground on a pop (`onPop`) is chosen
by contrast, and a pop used as TEXT gets a lighter "popText" variant in dark.

**P6. Content is never re-tinted.** Photos, flags, artwork, QR modules and share images
keep their own colours. Dark mode changes the plate around them, never the pixels.

**P7. Every pairing is measured, not eyeballed.** A new token or pairing lands with a
row in `contrast.py`, and the script runs in CI on the token files (§10).

**P8. Brand vs semantic split survives.** Coral = CTA, blue = interactive, mint/coral =
correct/wrong content meaning, a category pop = content meaning only (iOS-DESIGN §9.2,
tvOS-DESIGN §11.8). Direction C strains this rule; see §3.3.

---

## §3 The central problem, and three directions

In light mode an ink border and an ink slab are the darkest things on a pale page:
contrast 16:1, they carry the whole look. Put them on a dark page and both vanish
(`#1A1714` on `#1E1B18` is 1.05:1, which is exactly what Android ships today). There are
only three things the edge and the slab can become: light, coloured, or gone. The
directions below take the first two seriously (gone is what tvOS did, and it is not a
sticker any more).

### §3.1 Direction A: "Die-cut" (RECOMMENDED)

**Edge flips light; slab stays dark; canvas lifts to warm charcoal so the dark slab
still has something to fall on.**

The metaphor is literal: a real vinyl sticker has a pale die-cut margin. In dark mode
the 3px ink border becomes a 3px cream die-cut edge (`#E6DCCB`, 9.6:1 against the card),
and the hard 5px offset slab stays near-black (`#080706`) falling onto a charcoal canvas
(`#2A2521`). Cards lift one tone above the canvas (`#3A342E`), sheets one more
(`#453E37`), recessed plates (the reveal card, track, picture plate) drop below it
(`#1E1A17`). Pop-filled heroes keep their fill and gain the same cream edge, so the hero
reads as a sticker on a dark board.

- **Borders:** cream, full width (3px cards / 2.5px controls). Slightly dimmer than
  text so the edge never out-shouts the words inside.
- **Shadows:** stay a dark slab. Ratio to canvas is only 1.33:1, deliberately: the edge
  carries the boundary (11.8:1 vs canvas); the slab adds depth and, crucially, keeps the
  press-into-the-shadow interaction physically sensible. This is the Gumroad decision
  (§1), made for the same reason.
- **Elevation:** tone, per P3. Canvas < card < sheet; recessed plates below canvas.
- **Pops:** same fills. `onPop` is ink for coral / pink / teal / yellow / mint, white for
  blue / grape. Grape fill deepens to `#7C4DEF` (Windows' existing hover value) so white
  text passes.
- **Cost:** the slab is quieter than in light. The `Next` button (ink in light) becomes
  a cream button with ink text, also cream-edged: an inversion that reads correctly as
  "the primary neutral action".
- **Risks:** 3px cream edges on every row of a long list can feel busy; the existing
  "light list" rules (iOS-DESIGN §5.4, WEB-DESIGN §5.4) already drop the slab on ledger
  rows, and in dark those rows should also drop to a 1.5px edge at 55% opacity.

### §3.2 Direction B: "Negative"

**Edge AND slab flip to cream on a near-black canvas.** Everything ink becomes cream: the
photographic negative of the light sticker book. Canvas `#13110F`, card `#1F1B18`,
border and slab both `#F2E8D7`.

- **Strengths:** maximum graphic punch; the slab is as visible as it is in light
  (15.5:1); unmistakably the same design; the simplest mental rule ("swap ink and paper").
- **Weaknesses:** a bright slab under every card doubles the amount of cream on screen,
  so the brightest things in a dark UI are the decorations, not the content (it inverts
  P3: the shadow is lighter than the card it is under). Halation risk on OLED for
  readers with astigmatism. Gumroad tried a light shadow and called it "strange". It
  competes with the pops instead of framing them.
- **Where it is right:** a big projector slide in a dark bar, where graphic punch beats
  comfort. Offer it as a projector style, not an app theme (D6).

### §3.3 Direction C: "Color slab"

**The edge goes tonal; the hard slab takes a colour.** Neutral cards get a quiet tonal
edge (`#4D453D`), and the 5px slab becomes a pop: the question card's slab is the
category colour, game rows sit on blue, stat tiles on grape, the hero sits on a deep
coral (`#9E2F2B`). Very Memphis (the Memphis Group used flat coloured offsets), and the
most decorative of the three.

- **Strengths:** joyful; colour does the depth work so the screen glows rather than
  outlines; distinct from every other dark app.
- **Weaknesses (measured):** the tonal edge is 1.86:1 against the canvas and 1.55:1
  against the card, **failing WCAG 1.4.11** for anything tappable. Controls therefore
  need a second, stronger "control edge" (`#8F8478`, 3.98:1), so C has two edge systems
  where A and B have one. A category colour in a shadow is a category colour used as
  chrome, which tvOS-DESIGN §11.8 and iOS-DESIGN §9.2 forbid; adopting C means amending
  the brand/semantic split. Coloured slabs under colour-filled cards need a per-pop
  "deep" shade (seven new tokens).
- **Where it is right:** a celebratory surface (results, a streak milestone, the Club
  hub) might borrow one coloured slab as an accent in any direction.

### §3.4 Recommendation: Direction A, Die-cut

1. **It keeps all three parts of the identity** (edge, slab, pop) and keeps each one
   *doing the same job*: the edge bounds, the slab gives depth and the press target, the
   pop carries meaning. B keeps them but swaps their jobs (the slab becomes the
   brightest thing); C dissolves the edge.
2. **It agrees with every platform's elevation model** (lighter is higher), so native
   sheets, menus, Liquid Glass and Fluent surfaces sit naturally beside our cards. B and
   C fight the system on one axis each.
3. **It is the only one with production precedent** in this exact style (Gumroad's light
   35% border + pinned black shadow).
4. **It passes WCAG with one rule set**: every text and boundary pairing passes AA
   (Appendix A), with a single edge token. C fails 1.4.11 without a second edge system.
5. **It is the cheapest to build**: one `border` and one `shadow` token change meaning;
   no per-card slab colours, no new edge tier.

What A gives up: some of the slab's drama. If the owner finds A too calm on a real
device, the escalation path is to borrow C's coloured slab for the ONE primary hero per
screen (R-HOME-1 already gives each page exactly one), not to switch directions.

---

## §4 The token table (shared by all six platforms)

Semantic names first; every platform maps them to its own idiom (§8). "Light" is the
value shipping today on Apple/web/Android. "Dark" is Direction A. B and C values are in
`contrast.py`.

| Token | Role | Light (current) | Dark (A, Die-cut) | Notes |
|---|---|---|---|---|
| `bg` | page canvas | `#FBF3E4` | `#2A2521` | Warm charcoal, not black (P4) |
| `bgDeep` | recessed plate: reveal card, clock track, picture plate | `#F3E7CE` | `#1E1A17` | Darker than canvas = recessed |
| `surface` | card / option / chip fill | `#FFFFFF` | `#3A342E` | One step above canvas |
| `surfaceRaised` | sheets, dialogs, popovers, menus | `#FFFFFF` | `#453E37` | Apple "elevated", M3 container-high |
| `ink` | primary text, icons | `#1A1714` | `#F7EFE2` | 14.0:1 on bg, 11.0:1 on surface |
| `inkSoft` | secondary text, captions | `#6B6157` | `#C8BDAE` | ≥4.5:1 on every surface and tint |
| `border` | the sticker edge (3px cards, 2.5px controls) | `#1A1714` | `#E6DCCB` | The die-cut |
| `shadow` | the hard 5px offset slab | `#1A1714` | `#080706` | Stays dark |
| `scrim` | behind sheets/dialogs | `rgba(26,23,20,.38)` | `rgba(0,0,0,.55)` | |
| `coral` / `blue` / `yellow` / `mint` / `pink` / `teal` (fills) | CTAs, categories, states | `#FF5C5C` `#2D5BFF` `#FFC93C` `#2FCB8A` `#FF5DA2` `#13B6C9` | **unchanged** | P5 |
| `grape` (fill) | category, Create CTA | `#8B5CF6` | `#7C4DEF` | White on `#8B5CF6` is 4.23:1 (fails); `#7C4DEF` is 5.04:1. Recommend adopting in light too (D4) |
| `onCoral` `onPink` `onTeal` | text on those fills | `#FFFFFF` (fails, see §5) | `#1A1714` | Ink on coral 5.9:1, pink 6.2:1, teal 7.3:1 |
| `onYellow` `onMint` | text on light pops | `#1A1714` | `#1A1714` | Unchanged |
| `onBlue` `onGrape` | text on deep pops | `#FFFFFF` | `#FFFFFF` | Unchanged |
| `coralText` | coral as text (category labels, "wrong") | `#FF5C5C` (fails) | `#FF8A85` | |
| `blueText` | links, interactive text, selected tab | `#2D5BFF` | `#93AAFF` | |
| `yellowText` | yellow as text | → `ink` (legibleAccent) | `#FFD266` | Yellow is legible as text in dark |
| `mintText` / `correctText` | "correct", hit counts | `#1E9E6A` web / → ink on Apple | `#5FDDA6` | |
| `grapeText` `pinkText` `tealText` | accent text | the pop (fails) | `#BBA1FF` `#FF8FBF` `#4FD3E2` | |
| `tintBase` | what 18% category tints mix INTO | `#FFFFFF` | `surface` | `color-mix(pop 18%, tintBase)` |
| `onInk` | text on an ink-filled button (Next, toast) | `#FFFFFF` | `#1A1714` | The ink button becomes cream |
| `focusRing` | keyboard/remote focus | platform accent | `blueText` | |
| `qrPlate` / `qrModule` | QR | `#FFFFFF` / `#000000` | `#FFFFFF` / `#000000` | Never themed (§6) |

Metrics are unchanged in both modes: radius 18, border 3 (controls 2.5), slab offset 5.

**Per-platform names** (the token file is the only place a hex may appear):

| Token | Apple `Tidbits.Palette` | Web `:root` | Android | Windows `App.axaml` |
|---|---|---|---|---|
| bg | `.bg` | `--color-bg` | `TidbitsColors.bg` (new CompositionLocal) + `colorScheme.background` | `{DynamicResource TidbitsBg}` in Light/Dark ThemeDictionaries |
| bgDeep | `.bgDeep` | `--color-bg-deep` | `.bgDeep` / `surfaceContainerLowest`-ish | `TidbitsBgDeep` |
| surface | `.surface` | `--color-surface` | `.surface` + `colorScheme.surface` | `TidbitsSurface` |
| surfaceRaised | `.surfaceRaised` (new) | `--color-surface-raised` (new) | `surfaceContainerHigh` | `TidbitsSurfaceRaised` |
| ink / inkSoft | `.ink` / `.inkSoft` | `--color-ink` / `--color-ink-soft` | `onSurface` / `.inkSoft` | `TidbitsInk` / `TidbitsInkSoft` |
| border / shadow | `.border` / `.shadow` (new; today `border` doubles as shadow) | `--color-border` / `--color-shadow` (new) | `.border` / `.shadow` | `TidbitsBorder` / `TidbitsShadow` |
| pops | `.coral` ... (fills) + `Pop.text`, `Pop.on` | `--color-*` + `--color-*-text` + `--on-*` | `Pops.*` + `PopText.*` + `onAccent()` | `Brand*` + `Brand*Text` |

---

## §5 Contrast, in both modes (summary; full tables in Appendix A)

Computed by `docs/design/dark-mode/contrast.py` (WCAG 2.2 formula, 0.04045 threshold,
translucent tints composited over their real base). Thresholds: text 4.5:1, large text
3:1 (hero titles are 28px+ heavy, so they qualify), non-text boundaries 3:1.

### §5.1 Failures that exist in LIGHT mode today (shipping)

These are not caused by dark mode, but dark mode is the moment the pairing rules get
rewritten, so they are listed for a decision (D4).

| Pairing (where it ships) | Ratio | Need |
|---|---|---|
| White on teal: JOIN A GAME card, Marathon banner, `banner.join-banner-cta` | **2.45** | 4.5 (3.0 for the title) |
| White on pink: Expedition banner, pink category badges | **2.86** | 4.5 (3.0) |
| White on coral: Quick Play subtitle, Trivia Night card body, wrong answer, Start | **3.03** | 4.5 (titles pass at 3.0) |
| White on mint: web `.opt.correct`, `.traj.up` | **2.09** | 4.5 |
| White on grape: Create CTA, Weak-Spot banner, level badges | **4.23** | 4.5 (titles pass) |
| Windows `#FF5C35` + white (`Button.accent`) | **3.07** | 4.5 |
| Coral as text: "FILM & TV" category label on the question card, `.night-next` | **3.03** on white, 2.74 on cream | 4.5 |
| Teal as text (`.enum-count`), pink as text (`.expedition-instage`), grape as text (`.weakspot-reason`) | 2.22–4.23 | 4.5 |
| Mint as text on white (web `.ans`) | **2.09** | 4.5 |
| Correct-text `#1E9E6A` on white (web `.vs-line.hit`) | 3.41 | 4.5 |
| Blue link on the reveal card (`bgDeep`) | 4.23 | 4.5 |

Everything else in light passes, most of it by a wide margin (ink on paper 16:1).

### §5.2 Dark, Direction A (recommended)

**Every text and boundary pairing passes AA.** Lowest text pairs: inkSoft on the mint
18% tint 5.06:1; white on grape `#7C4DEF` 5.04:1; white on blue 5.18:1. Edge vs canvas
11.8:1. Pop fills read against the canvas on their own (blue is the weakest at 3.08:1,
and it has the cream edge as well). The slab is 1.33:1 by design (§3.1).

### §5.3 Dark, Direction B

All text passes (same text tokens as A). Edge and slab 15.5:1. No failures.

### §5.4 Dark, Direction C

Text passes. **Fails 1.4.11:** tonal edge vs canvas 1.86:1, vs card 1.55:1. Fixable only
with a second control-edge token (`#8F8478`, 3.98:1), which the mockup uses on answers,
the HUD and the track.

---

## §6 How specific content behaves

**Pictures (Picture ID, Atlas, Stories art).** Never inverted, never re-tinted (P6). They
sit on the recessed `bgDeep` plate inside the cream edge. A white-background PNG (most
Wikimedia diagrams and logos) gets a 10–12% brightness reduction in dark only, which is
the HIG's "soften white backgrounds" instruction; photos with no white field look the
same either way. Flags keep their colours exactly (a flag is content). Apple: route
through the existing `ImagePipeline` so the dim is applied once, not per call site.

**Category colours.** Same hue as fills in both modes, on every platform (a History card
is the same yellow on a phone and a TV). As text they use the `*Text` variant.
Category-coloured dots in Records keep their fill and swap their 1.5px ring from ink to
`border`.

**Correct / wrong.** Fills unchanged (mint / coral). Text on them: ink in both
(`onMint`, and `onCoral` becomes ink in dark). Never rely on hue alone: keep the ✓ / ✕
glyph on every revealed option (it already exists) because coral vs mint is a red/green
pair (Microsoft: ~8% of men are red-green colour blind).

**Dimmed (unchosen) answers.** 45% opacity works in both modes (verified in the mockup);
in dark the dimmed option's text resolves to about inkSoft, still readable after the
reveal.

**Launch screens.** Stay the coral brand splash in BOTH modes (`LaunchBackground`
colorset, Android `brand_background #FF746F`). It is a two-hundred-millisecond brand
moment, not a surface, and coral against either first frame is fine. What must change:
the first frame after it must already be themed (no cream flash in dark). Android 12+:
call `UiModeManager.setApplicationNightMode` when the in-app setting changes so the
system splash matches (Android docs, §1). Web: the pre-paint attribute in §8.1.

**App icons.** Unchanged. iOS 18+ offers dark and tinted icon variants; a dark variant
of the coral "T" sticker (coral tile, cream die-cut edge, dark slab) is optional polish,
not a requirement. Store screenshots stay light (they are marketing; one set).

**QR codes.** Always black modules on a white plate with a 4-module quiet zone, in every
mode and on every platform (`Core/Design/QRCode.swift` already outputs black-on-white;
keep it). In dark the white plate wears the sticker frame (cream edge + dark slab) so it
reads as a deliberate card, not a hole in the screen. Never invert the code: many
scanners do not read light-on-dark codes.

**The live projector (big screen).** Today: Mac = cream sticker (pinned light), Windows
= navy `#0A0A12` (hard-coded), a cross-platform mismatch. Proposal: the projector follows
a **host setting** ("Projector: Light / Dark"), stored with the event, NOT the laptop's
appearance, because the room decides (a lit pub wants light, a dark bar wants dark, and
the host's laptop theme is unrelated). Dark projector = Direction A tokens; Direction B
("Negative") is a candidate as a third "high punch" projector style (D6). Default:
Dark, since most trivia nights run in dim rooms and a cream slide floods the room. The
join QR stays white-plated.

**Share images (results card, Link Wall grid, recap).** Always rendered in LIGHT tokens
regardless of the sharer's mode: they are seen in other people's feeds, in either mode,
and a light card with ink edges is the recognisable artefact. (Apple `ImageRenderer`
call sites must set `.environment(\.colorScheme, .light)` explicitly once the app can be
dark, or they will silently render dark.)

**Emoji grid shares (text).** Unaffected.

**Web content inside the app (Wikipedia links).** Opens in the system browser /
`SFSafariViewController`, which follows the system. Nothing to do.

---

## §7 Follow-system vs an in-app Appearance setting

The platforms disagree:
- Apple HIG: "Avoid offering an app-specific appearance setting."
- Android: "You can let users change the app's theme" with Light / Dark / System default.
- Windows: per-app override is supported and common in Store apps.
- Web: an in-page toggle is common; the OS preference is the default.

**Recommendation (D2): one Settings row, "Appearance: System / Light / Dark", default
System, on every platform except tvOS.** Rationale that outweighs the HIG here: the
pre-dark Tidbits audience has years of muscle memory for the cream look, and trivia
nights put the app in front of people in dark rooms on someone else's phone. A player
who loves the cream sticker book on a dark-mode phone should be able to keep it. Place
it under its own "Appearance" header at the top of Settings (mockup:
`dark-mode-settings.png`), with the caption "System follows your device. Pick Light or
Dark to keep Tidbits one way." It is a three-segment native control per platform
(SwiftUI `Picker(.segmented)`, M3 `SingleChoiceSegmentedButtonRow`, Fluent
`SegmentedControl`/`ComboBox`, a web radio group styled as chips). Per
settings-is-where-accounts-live and R-CLUB-1, it lives only in Settings.

If the owner prefers the HIG reading, ship System-only on Apple and keep the row on
Android/web/Windows: that is a legitimate "same verb, native idiom" split and should be
recorded in PARITY.md either way.

tvOS: no setting; always dark (§8.4).

---

## §8 Per-platform implementation plan

Effort: S ≤ 1 day, M 2–4 days, L 5–8 days (agent-days, including bench QA in both
modes). Risk is the chance of a silent legibility regression.

### §8.1 Web (M, risk low–medium)

- `index.html`: `<meta name="color-scheme" content="light dark">`; two theme-color
  metas with `media="(prefers-color-scheme: …)"`; a tiny head script that sets
  `document.documentElement.dataset.theme` from `localStorage` before first paint (the
  in-app override), falling back to the media query.
- `css/styles.css`: keep every token in `:root`; add the dark set as
  `@media (prefers-color-scheme: dark) { :root:not([data-theme=light]) {…} }` plus
  `:root[data-theme=dark] {…}` (or `light-dark()` per token with `color-scheme` driven by
  the attribute; both are Baseline, the override block is easier to read). Add
  `--color-shadow`, `--color-surface-raised`, `--color-*-text`, `--on-*`, `--tint-base`.
  Replace the 38 hex / 9 rgba / 8 `white` literals; `color-mix(…, white)` →
  `color-mix(…, var(--tint-base))`; `.btn { color:#fff }` → `var(--on-…)`.
- `js/app.js`, `js/live.js`, `js/store.js`: 53 pop literals are category data; keep the
  hex as the identity but read the text variant from CSS (`getComputedStyle`) or map to
  class names; 65 inline `style.background/color` writes need auditing (most set a
  category fill: fine; any that set text colour must use the `*-text` variant).
- Settings: Appearance radio group. `sw.js` `const CACHE` bump (memory
  `sw-cache-bump-on-shell-change`).
- Verify: headless Chrome with `--force-dark-mode`/emulated `prefers-color-scheme`,
  pixel-read PNGs at 375px.

### §8.2 Apple iOS / iPadOS (incl. iPhone Duo) and macOS (L, risk medium–high)

Shared `Core/Design/Design.swift`, so one change set covers both:
- Make `Tidbits.Palette` dynamic: either asset-catalog colour sets (Any + Dark) or
  `Color(UIColor { $0.userInterfaceStyle == .dark ? … : … })` /
  `NSColor(name:dynamicProvider:)` behind `#if os`. Asset catalog is the HIG's
  recommended route and gives Increase Contrast variants for free (add High Contrast
  appearances for `border`, `inkSoft`). Add `surfaceRaised`, `shadow`, the `*Text` set.
- **Replace `legibleForeground` / `legibleAccent` equality checks** with a `Pop` enum
  (`.coral … .teal`) carrying `fill`, `text`, `on`; 105 call sites migrate mechanically.
  This is the riskiest step: an equality check against a dynamic colour can silently
  fall through to the wrong branch.
- `ChunkyCard`: slab uses `Palette.shadow`, stroke uses `Palette.border` (today both
  are `border`); the opaque base under translucent tints keeps working (it uses `bg`).
  `ChunkyButtonStyle` default `textColor: .white` → `Pop.coral.on`.
- Audit the ~24 `.white` FILLS (each is a surface that would stay white) and 28 `.white`
  foregrounds in iOS/macOS/Core; ~350 `.white/.black` total to grep-review.
- Remove the light pins: `UIUserInterfaceStyle` from **`project.yml`** (never the
  generated plist; memory `macos-appstore-submission` / xcodegen), the three
  `.preferredColorScheme(.light)` sites. Replace with
  `.preferredColorScheme(appearance.colorScheme)` (nil = system) on **every** scene,
  including the macOS `Settings {}` scene, which does not inherit WindowGroup
  environment (memory `macos-settings-scene-env-crash`).
- `AccentColor` colorset: give it the blue / blueText pair (today it is the template
  `#0047FF`).
- iOS `Form`-based Settings: `scrollContentBackground(.hidden)` + `bg`/`surfaceRaised`
  so sheets are warm charcoal, not system grey.
- Liquid Glass tab bar and toolbars adapt by themselves; check legibility over the cream
  edges with Reduce Transparency on.
- iPhone Duo (iOS-DESIGN §13): no appearance-specific layout; verify both displays and
  the trailing strip, where system chrome follows the system appearance, not the app's
  override (accept it).
- `ImageRenderer` share cards: pin `.colorScheme(.light)` (§6).
- macOS projector window: drive from the event's projector setting (§6), not the pin.
- **Files:** `Core/Design/Design.swift`, `Assets.xcassets` (new colour sets),
  `App/TidbitsTriviaApp.swift`, `project.yml`, `iOS/Views/SettingsView.swift`,
  `macOS/*Settings*`, `macOS/MacLiveBigScreen_macOS.swift`,
  `macOS/MacLiveProjectorSnapshot_macOS.swift`, every file with a `.white` fill.

### §8.3 Android (M, risk medium; partially live today)

- `ui/theme/Color.kt`: add a `TidbitsColors` data class (bg, bgDeep, surface,
  surfaceRaised, ink, inkSoft, border, shadow, pop text/on) with Light and Dark
  instances provided through a `CompositionLocal` from `AppTheme`; map M3 roles
  (`background`, `surface`, `surfaceContainer*`, `onSurface`, `outline`) to the same
  values so stock components agree. Replace `BrandBackground/BrandSurface` with the A
  values.
- `ChunkyCard` (`AppRoot.kt:3006`) and the 15 `BorderStroke(…, Ink)` sites →
  `LocalTidbits.current.border`; add the offset slab if Android is to match the other
  platforms (today Android has the edge but no slab: a pre-existing parity gap worth a
  PARITY note).
- 14 `color/tint = Ink` → `ink`; `Color(0xFFF3D1CD)` ×2 → a `wrongTint` token;
  `accentText()` → read the resolved theme, not `isSystemInDarkTheme()`.
- `res/values/themes.xml`: parent `Theme.DeviceDefault.Light.NoActionBar` → a DayNight
  parent so the window background and system dialogs match.
- Appearance setting in `store` → `AppTheme(darkTheme = …)` +
  `UiModeManager.setApplicationNightMode` on API 31+.
- Android TV shares the theme: TV launchers are dark, so TV should resolve to dark by
  default (matching tvOS); verify on the onn and Fire TV.
- **Interim (D1):** `AppTheme(darkTheme = false)` today, one line, until this lands.

### §8.4 tvOS (S, risk low)

- Keep `TVTheme` and the dark-first inversion (tvOS-DESIGN §5.1, load-bearing). No
  appearance setting on tvOS.
- When the universal `Info.plist` light pin is removed for iOS, pin tvOS to
  `.preferredColorScheme(.dark)` so system sheets, alerts and the keyboard finally match
  the dark app (today they are light).
- Optional alignment: adopt the shared `*Text` pop variants for pop-as-text on the TV
  (`legibleAccent` on `TVTheme.panel` has the same light-pop-as-text failures in
  reverse).

### §8.5 Windows (M, risk medium; partially live today)

- `App.axaml`: move brand tokens into `ResourceDictionary.ThemeDictionaries` (`Light`,
  `Dark`) with the §4 keys; `DynamicResource` everywhere. FluentAvalonia's own brushes
  already adapt.
- Decide the coral (D5): `#FF5C35` vs `#FF5C5C`. Every other platform ships `#FF5C5C`;
  CLAUDE.md's table still lists the template `#FF5C35/#0047FF`. Fix the doc and Windows
  together.
- Replace 96 axaml hex + 94 C# hex + 107 White/Black literals; `Button.accent`'s pinned
  white text becomes `onCoral` (ink in dark).
- `Border.card` is a soft Fluent card on Windows (1px stroke, blur shadow), not the
  sticker (WINDOWS-DESIGN §5.2 says it should be the chunky analog). In dark, either keep
  Fluent's adaptive card or adopt the die-cut; adopting it closes the existing §5.2 gap.
- Projector: replace hard-coded `#0A0A12` / `#1C1C28` with the projector-theme tokens.
- Appearance setting → `Application.RequestedThemeVariant` (Default / Light / Dark).
- Headless visual gate: baselines double (light + dark), captured on `windows-latest`
  in the same change (memory `windows-gate-baseline-refresh`).

### §8.6 iMessage extensions (follow the system)

**Amended 2026-12-12 (Apple implementation):** the extension FOLLOWS THE SYSTEM. It
cannot read the app's Appearance setting (a separate process with no shared
defaults), and a light island inside a dark Messages sheet is the mismatch this
design exists to remove. The white-on-white bug that caused the pin was a fixed
white field under a system-coloured label; every colour in `MsgPalette`
(`TidbitsMessages/RoundViews.swift`) is now a light/dark pair, so the field and its
text flip together. The bubble image (`BubbleImage.swift`) stays light: it is a
share artefact seen in other people's threads (§6).

### §8.7 Total

| Platform | Effort | Risk |
|---|---|---|
| Web | M | low–medium |
| Apple iOS/iPadOS/macOS | L | medium–high |
| tvOS | S | low |
| Android | M | medium |
| Windows | M | medium |
| Docs (this doc to binding, six design-doc pointers, PARITY rows, CLAUDE.md token table, DECISIONS entry) | S | low |

**About 3 to 4 weeks of sequential agent work**, Apple being half of it. Suggested
order: Android + Windows interim pins (D1, minutes) → tokens + `contrast.py` CI gate →
web (fastest feedback, headless-verifiable) → Apple → Android → Windows → tvOS pin.

---

## §9 Notes and edge cases

- **Increase Contrast / prefers-contrast / Windows contrast themes.** In dark,
  Increase Contrast raises `inkSoft` to `#E0D6C8` and `border` to `#FFF7EA`; in light it
  can deepen `inkSoft` to `#4F463E` (measured: 7.3:1 on the dark sheet, 11.5:1 edge on the dark card, 7.5:1 on the light recessed plate, all AAA). Windows high-contrast themes override everything:
  let them (Microsoft: the system "will override your RequestedTheme").
- **Reduce Transparency.** Liquid Glass bars fall back to opaque `surfaceRaised`.
- **Switching while running.** Auto (sunset) switching can flip mid-game; nothing holds
  state in colour, so a flip must not rebuild the game view (same rule as iOS-DESIGN
  §13.3 folding).
- **Host and player on different modes.** Live rooms sync no colour; each device
  renders its own tokens. The white-label host accent (Wave D `brandHex`) needs a
  contrast check against both canvases at entry time.

## §10 Test plan

1. **Token CI gate:** `contrast.py` runs on every change to a token file and fails the
   build on any AA failure in either mode (extend it to parse `Design.swift`,
   `styles.css`, `Color.kt`, `App.axaml` so the four copies cannot drift; a parity guard
   per cross-platform-parity-discipline, with a negative control).
2. **Screens × modes matrix** on the real bench (memory `real-devices-not-simulators`),
   both appearances: Home, every game mode's question + reveal + results, Records +
   drill-ins, Settings, paywall/Club hub, Customize, Live join + joiner, onboarding.
   `qa_suite.py` scenarios gain an `appearance` axis (iOS `SIMCTL_CHILD_`-style env hook
   `TIDBITS_APPEARANCE=dark` on real devices via launch args, Android `--es appearance
   dark` debug extra, web `?appearance=dark`, Windows hook). Grade from the glass.
3. **Degenerate states** (memory `audit-the-degenerate-outcome`): empty Records, zero
   streak, offline banner, error banners, a 1x1 failed picture, a Link Wall solved and
   failed, a tie on the projector. Empty/error states are where hard-coded `.white`
   hides.
4. **Accessibility:** Increase Contrast, Reduce Transparency, largest Dynamic Type,
   VoiceOver/TalkBack unaffected, Windows high-contrast theme.
5. **Live switch:** toggle system appearance mid-question on each platform; the answer
   and timer survive.
6. **Artefacts in dark mode stay light:** share image PNG, QR scanned by two phones from
   a dark projector at 3 m, print sheets (`MacLivePrint_macOS.swift`).
7. **Windows:** dark visual baselines on `windows-latest`; Mac-head render is not the
   gate.
8. **The "ink anywhere" sweep:** grep each platform for raw ink/white/black literals
   after migration; any survivor needs a one-line justification or a token.

---

## §11 Decisions the owner must make

| # | Decision | Recommendation |
|---|---|---|
| D1 | Android and Windows already go (badly) dark on dark-mode devices. Pin both to light now as a hotfix? | **Yes**, confirm on the bench first, then pin until §8 ships. |
| D2 | In-app Appearance setting (System / Light / Dark) or follow-system only? | **Setting on every platform but tvOS**, default System (§7). |
| D3 | Which direction: A Die-cut, B Negative, C Color slab? | **A.** Look at the four PNGs. |
| D4 | Fix the light-mode contrast failures in the same pass (ink text on coral / pink / teal, grape `#7C4DEF`, darker coral/teal/pink TEXT variants)? This visibly changes the light look: QUICK PLAY becomes ink-on-coral. | Recommend **yes for text-on-fill below title size and all pop-as-text**; the owner may keep white hero TITLES (they pass the 3:1 large-text rule on coral and grape, but not on teal or pink). |
| D5 | One coral and one blue everywhere: `#FF5C5C`/`#2D5BFF` (Apple, web, Android) vs `#FF5C35`/`#0047FF` (Windows, CLAUDE.md, AccentColor). | **`#FF5C5C`/`#2D5BFF`**; fix Windows + CLAUDE.md + AccentColor. |
| D6 | Projector theme: host setting (Light / Dark, maybe a "Negative" high-punch style), default Dark? | **Host setting, default Dark**; unify Mac and Windows. |
| D7 | tvOS stays dark in both modes; Android TV resolves dark by default to match. | **Yes.** |
| D8 | Share images always light. | **Yes.** |

---

## §12 Apple implementation notes (2026-12-12, Decision 064)

What building it on iOS, iPadOS, macOS, tvOS and the iMessage extension settled,
including the places this document was wrong or silent.

1. **Light pop-as-text values** (§4 gave only the failing light values). Chosen to
   pass 4.5:1 on white and cream, keeping the hue: coralText `#C42B2B`, blueText
   `#2049E8`, mintText `#187049`, grapeText `#6B3FE0`, pinkText `#C41A63`, tealText
   `#0B7380`; yellowText stays ink. Dark values as §4. A pop used as an ICON keeps
   its fill (non-text, 3:1); a pop used as TEXT uses the variant.
2. **The coral hero title is white in BOTH modes, not ink in dark** (the mockup
   draws QUICK PLAY in ink on the dark board). A coral card is a "light island"
   (item 3), so its content resolves light tokens, and D4 keeps white hero titles on
   coral; one look per pop (P5). Sub-title lines on coral are ink in both modes.
3. **New rule: a light pop card is a light island.** The doc assumed every `ink`
   inside a yellow / mint / coral / pink / teal card would be found and swapped.
   There were too many to trust that (Daily, the streak card, every pop hero), and
   missing one is cream text on yellow at 1.2:1. `chunkyCard(fill:)` measures its
   fill's luminance (not an equality check, so it cannot fall through on a dynamic
   colour) and resolves its content in light tokens above 0.2. Translucent tints and
   themed surfaces measure dark in dark mode and are left alone.
4. **`.preferredColorScheme(nil)` is not used for "System".** Going back to nil from
   an explicit scheme does not reliably release the override. iOS sets every window's
   `overrideUserInterfaceStyle`; macOS sets `NSApp.appearance`. tvOS pins dark with
   `.preferredColorScheme(.dark)`, which never needs releasing.
5. **The projector theme is a host-level setting, not stored "with the event".** The
   event file is a cross-platform contract with Windows (docs/LIVE-EVENT-FILE.md);
   adding a field there belongs with the Windows pass. On the Mac it lives in
   `tidbits.projector.theme` (default Dark), in the cockpit's Big Screen menu and the
   menu bar, beside the A8.7 element switches; `TIDBITS_PROJECTOR_THEME` overrides it
   for one launch. Deliberately dark slides (category board, round intro) use
   `inkFixed`.
6. **A bug the dark board exposed:** revealed answer buttons were `.plain` and
   `.disabled`, and the system dims a disabled plain button, so the correct answer
   had always been a half-strength mint. Invisible in light (pale mint, ink text),
   ink on dark green in dark. The answer button now has its own style; the reveal is
   full strength in both modes (a small, intended light change).
7. **Native grouped Forms stay system grey in light** (no visible light change);
   in dark they take the charcoal canvas with `surfaceRaised` rows
   (`tidbitsGroupedBackground()`). Sign in with Apple is black in light, white in dark.
8. **Mac verification** was build-only plus offline reasoning: the owner's firewall
   prompts on a new local build, so the Mac app was not launched (see the Decision).

## §13 Web implementation notes (2026-12-12, Decision 066)

1. **§8.1's CSS shape was changed.** Instead of `@media (prefers-color-scheme: dark)
   { :root:not([data-theme=light]) }` plus a `[data-theme=dark]` copy (the dark set
   written twice), a synchronous `js/theme.js` resolves System itself and always sets
   `data-theme`, so there is one dark block. `light-dark()` was rejected: a browser
   without it gets an invalid value for every token (a broken page, not a light one).
2. **§0's web count undercounted chrome.** It called the JS literals "category pops,
   mostly data". Most of the ~60 literals in `live.js` and the Night host's injected
   stylesheets were chrome: a third ink (`#231E1A`), a grey (`#8a8078`), white fills,
   the template coral `#FF5C35` and blue `#0047FF`. One was a shipping light-mode bug:
   the Live "Add friend" button was white text on cream.
3. **§6 "keep the ✓ / ✕ glyph (it already exists)" was true on Apple only.** The web's
   revealed answers were coral vs mint with no glyph; they now carry ✓ / ✕ and a
   screen-reader phrase.
4. **Sheets follow §12.7, not §4.** A web dialog is the charcoal canvas (`--color-sheet`)
   with `surface` rows, as Apple shipped, rather than a `surfaceRaised` sheet.
5. **Light pop-as-text values** are §12.1's (Apple), applied to every web pop-as-text
   site including links (`--color-blue-text`), so the 4.23:1 "blue link on the reveal
   plate" failure in §5.1 is closed on the web too.
6. **The web projector is the Night host overlay.** It takes the host's "Big screen"
   choice (default Dark, key `tidbits.projector.theme`) as a class on the overlay, so a
   light laptop can drive a dark big screen. The web renders no QR and no share image,
   so §6's "always light" artefacts do not arise here.

## §14 Android implementation notes (2026-12-12, Decision 067)

1. **`Ink` became a composable token, not a constant.** §8.3 planned to swap the 15
   `BorderStroke(…, Ink)` and 14 `color = Ink` sites one by one. Making `Ink` a
   `@Composable` getter over `LocalTidbits` fixed all of them at once, and the compiler
   proved no non-composable use was left. Ink that must NOT theme (text on a pop, a QR
   module) is `InkFixed`.
2. **§8.3's slab, once added, showed through every translucent card.** A 5dp slab drawn
   behind a card whose fill is a pop at 18% alpha darkened stat boxes, selected formats
   and the paywall hero in LIGHT mode. The card now draws an opaque `surface` base under
   any translucent fill (Apple's "opaque base under translucent tints", §8.2).
3. **The light island is luminance over the surface, as Apple's §12.3**, applied only in
   dark (in light every fill is already in light tokens). The pop card's cream edge is
   read OUTSIDE the island, or the island would hand it light-mode ink.
4. **Text buttons are blue, not coral.** M3 colours a `TextButton` with `primary`; coral
   as text is 2.74:1 on cream. Every `TextButton` uses `linkButtonColors()` (blueText),
   matching Apple's blue accent; coral stays the CTA fill with ink text (`onPrimary`).
5. **§8.3's "DayNight parent" needed one correction:** there is no
   `Theme.DeviceDefault.DayNight.NoActionBar`; the parent is `Theme.DeviceDefault.DayNight`
   with `windowActionBar=false`/`windowNoTitle=true`. On API 31+
   `setApplicationNightMode(MODE_NIGHT_AUTO)` reliably releases an explicit choice back to
   System (the problem Apple hit in §12.4 did not appear), verified live on a dark-mode
   Pixel.
6. **The Appearance setting persists in the app's SharedPreferences `Store`, not
   DataStore,** because it must be read synchronously before the first frame and every
   other setting already lives there.
7. **Android TV is pinned dark with no row** (D7), as tvOS; seen on the onn dongle and a
   Fire TV.

## §15 Windows implementation notes (2026-12-12, Decision 068)

1. **§8.5's "FluentAvalonia's own brushes already adapt" was half true.** They adapt
   to Fluent's greys, not to these tokens, so the nav pane, dialogs and Settings rows
   sat on cool grey beside warm cards. The token file re-points the Fluent brush keys
   (`TextFillColorPrimaryBrush`, `NavigationViewContentBackground`,
   `CardBackgroundFillColorDefaultBrush`, `ContentDialogBackground`, the focus
   strokes) at the same values. App-level resources win over the theme's.
2. **A light island needs its Foreground re-bound on Windows.** A Light
   `ThemeVariantScope` changes which resources resolve inside it, but the inherited
   text colour was resolved above it, so text in a yellow card stayed cream (1.2:1).
   `Tok.Light` binds `TextElement.Foreground` to `TidbitsInk` inside the scope.
3. **Code-built views must BIND tokens, not read them.** Most Windows screens are
   built in C#; a brush read once at construction would ignore a live Appearance
   switch and the projector's own theme. `Tok.Fg/Back/Edge/Fill` bind the resource.
4. **§0 undercounted the Windows chrome literals the same way it did the web's.**
   Beyond the counted hex, the projector, the cockpit tally, standings rows (brushes
   baked into a view model record), the Link Wall and Records' pie each carried their
   own palette; the Link Wall's blue and grape solved groups were ink on blue, 3.4:1,
   a light-mode failure the audit did not list.
5. **The projector theme is per-host, as §12.5 settled for the Mac** (`ProjectorTheme`
   in settings.json, default Dark, cockpit Screen menu), not stored in the event file.
   A host brand colour is still drawn as entered; with no brand, the default coral is
   drawn with `coralText` on the big screen, because the fill is 2.74:1 on a light slide.
6. **§6's share images do not arise:** Windows shares text to the clipboard only.
7. **Mica** (WINDOWS-DESIGN §2.4) is kept as a hint, not a surface: the die-cut needs
   the warm canvas, and the frame's caption follows the app's resolved theme instead.

## Appendix A — Full contrast tables

Generated by `python3 docs/design/dark-mode/contrast.py --md` on 2026-12-12. "n/a" rows
are informational (no WCAG threshold applies: a hard shadow, a fill step, the edge of a
filled card against the canvas).

#### Light (shipped)

| Pairing | FG | BG | Ratio | Need | Result |
|---|---|---|---|---|---|
| ink on bg | `#1A1714` | `#FBF3E4` | 16.18 | 4.5 | PASS |
| ink on surface | `#1A1714` | `#FFFFFF` | 17.85 | 4.5 | PASS |
| ink on bgDeep | `#1A1714` | `#F3E7CE` | 14.56 | 4.5 | PASS |
| ink on surfaceRaised | `#1A1714` | `#FFFFFF` | 17.85 | 4.5 | PASS |
| inkSoft on bg | `#6B6157` | `#FBF3E4` | 5.48 | 4.5 | PASS |
| inkSoft on surface | `#6B6157` | `#FFFFFF` | 6.05 | 4.5 | PASS |
| inkSoft on bgDeep | `#6B6157` | `#F3E7CE` | 4.93 | 4.5 | PASS |
| text on coral fill | `#FFFFFF` | `#FF5C5C` | 3.03 | 4.5 | FAIL |
| coral hero title (large) on fill | `#FFFFFF` | `#FF5C5C` | 3.03 | 3.0 | PASS |
| text on blue fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 4.5 | PASS |
| blue hero title (large) on fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 3.0 | PASS |
| text on yellow fill | `#1A1714` | `#FFC93C` | 11.62 | 4.5 | PASS |
| yellow hero title (large) on fill | `#1A1714` | `#FFC93C` | 11.62 | 3.0 | PASS |
| text on mint fill | `#1A1714` | `#2FCB8A` | 8.52 | 4.5 | PASS |
| mint hero title (large) on fill | `#1A1714` | `#2FCB8A` | 8.52 | 3.0 | PASS |
| text on grape fill | `#FFFFFF` | `#8B5CF6` | 4.23 | 4.5 | FAIL |
| grape hero title (large) on fill | `#FFFFFF` | `#8B5CF6` | 4.23 | 3.0 | PASS |
| text on pink fill | `#FFFFFF` | `#FF5DA2` | 2.86 | 4.5 | FAIL |
| pink hero title (large) on fill | `#FFFFFF` | `#FF5DA2` | 2.86 | 3.0 | FAIL |
| text on teal fill | `#FFFFFF` | `#13B6C9` | 2.45 | 4.5 | FAIL |
| teal hero title (large) on fill | `#FFFFFF` | `#13B6C9` | 2.45 | 3.0 | FAIL |
| coral as text on surface | `#FF5C5C` | `#FFFFFF` | 3.03 | 4.5 | FAIL |
| coral as text on bg | `#FF5C5C` | `#FBF3E4` | 2.74 | 4.5 | FAIL |
| blue as text on surface | `#2D5BFF` | `#FFFFFF` | 5.18 | 4.5 | PASS |
| blue as text on bg | `#2D5BFF` | `#FBF3E4` | 4.70 | 4.5 | PASS |
| yellow as text on surface | `#1A1714` | `#FFFFFF` | 17.85 | 4.5 | PASS |
| yellow as text on bg | `#1A1714` | `#FBF3E4` | 16.18 | 4.5 | PASS |
| mint as text on surface | `#1A1714` | `#FFFFFF` | 17.85 | 4.5 | PASS |
| mint as text on bg | `#1A1714` | `#FBF3E4` | 16.18 | 4.5 | PASS |
| grape as text on surface | `#8B5CF6` | `#FFFFFF` | 4.23 | 4.5 | FAIL |
| grape as text on bg | `#8B5CF6` | `#FBF3E4` | 3.84 | 4.5 | FAIL |
| pink as text on surface | `#FF5DA2` | `#FFFFFF` | 2.86 | 4.5 | FAIL |
| pink as text on bg | `#FF5DA2` | `#FBF3E4` | 2.59 | 4.5 | FAIL |
| teal as text on surface | `#13B6C9` | `#FFFFFF` | 2.45 | 4.5 | FAIL |
| teal as text on bg | `#13B6C9` | `#FBF3E4` | 2.22 | 4.5 | FAIL |
| link (blue text) on bgDeep reveal | `#2D5BFF` | `#F3E7CE` | 4.23 | 4.5 | FAIL |
| correct label text on surface | `#1E9E6A` | `#FFFFFF` | 3.41 | 4.5 | FAIL |
| label on ink button (Next) | `#FFFFFF` | `#1A1714` | 17.85 | 4.5 | PASS |
| web .opt.correct / .traj.up: white on mint | `#FFFFFF` | `#2FCB8A` | 2.09 | 4.5 | FAIL |
| web .ans: mint text on surface | `#2FCB8A` | `#FFFFFF` | 2.09 | 4.5 | FAIL |
| Windows BrandPrimary #FF5C35 + white | `#FFFFFF` | `#FF5C35` | 3.07 | 4.5 | FAIL |
| ink on grape 18% tint | `#1A1714` | `#EAE2FD` | 14.27 | 4.5 | PASS |
| inkSoft label on grape tint | `#6B6157` | `#EAE2FD` | 4.84 | 4.5 | PASS |
| ink on blue 18% tint | `#1A1714` | `#D9E1FF` | 13.74 | 4.5 | PASS |
| inkSoft label on blue tint | `#6B6157` | `#D9E1FF` | 4.65 | 4.5 | PASS |
| ink on mint 18% tint | `#1A1714` | `#DAF6EA` | 15.60 | 4.5 | PASS |
| inkSoft label on mint tint | `#6B6157` | `#DAF6EA` | 5.28 | 4.5 | PASS |
| card edge: border vs bg | `#1A1714` | `#FBF3E4` | 16.18 | 3.0 | PASS |
| card edge: border vs surface | `#1A1714` | `#FFFFFF` | 17.85 | 3.0 | PASS |
| hard shadow vs bg | `#1A1714` | `#FBF3E4` | 16.18 | - | n/a |
| surface vs bg (fill step) | `#FFFFFF` | `#FBF3E4` | 1.10 | - | n/a |
| coral fill edge vs bg | `#FF5C5C` | `#FBF3E4` | 2.74 | - | n/a |
| blue fill edge vs bg | `#2D5BFF` | `#FBF3E4` | 4.70 | - | n/a |
| yellow fill edge vs bg | `#FFC93C` | `#FBF3E4` | 1.39 | - | n/a |
| mint fill edge vs bg | `#2FCB8A` | `#FBF3E4` | 1.90 | - | n/a |
| grape fill edge vs bg | `#8B5CF6` | `#FBF3E4` | 3.84 | - | n/a |
| pink fill edge vs bg | `#FF5DA2` | `#FBF3E4` | 2.59 | - | n/a |
| teal fill edge vs bg | `#13B6C9` | `#FBF3E4` | 2.22 | - | n/a |
| border vs coral fill (die-cut on hero) | `#1A1714` | `#FF5C5C` | 5.90 | - | n/a |

#### Dark A Die-cut

| Pairing | FG | BG | Ratio | Need | Result |
|---|---|---|---|---|---|
| ink on bg | `#F7EFE2` | `#2A2521` | 13.28 | 4.5 | PASS |
| ink on surface | `#F7EFE2` | `#3A342E` | 10.76 | 4.5 | PASS |
| ink on bgDeep | `#F7EFE2` | `#1E1A17` | 15.14 | 4.5 | PASS |
| ink on surfaceRaised | `#F7EFE2` | `#453E37` | 9.21 | 4.5 | PASS |
| inkSoft on bg | `#C8BDAE` | `#2A2521` | 8.19 | 4.5 | PASS |
| inkSoft on surface | `#C8BDAE` | `#3A342E` | 6.63 | 4.5 | PASS |
| inkSoft on bgDeep | `#C8BDAE` | `#1E1A17` | 9.34 | 4.5 | PASS |
| text on coral fill | `#1A1714` | `#FF5C5C` | 5.90 | 4.5 | PASS |
| coral hero title (large) on fill | `#1A1714` | `#FF5C5C` | 5.90 | 3.0 | PASS |
| text on blue fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 4.5 | PASS |
| blue hero title (large) on fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 3.0 | PASS |
| text on yellow fill | `#1A1714` | `#FFC93C` | 11.62 | 4.5 | PASS |
| yellow hero title (large) on fill | `#1A1714` | `#FFC93C` | 11.62 | 3.0 | PASS |
| text on mint fill | `#1A1714` | `#2FCB8A` | 8.52 | 4.5 | PASS |
| mint hero title (large) on fill | `#1A1714` | `#2FCB8A` | 8.52 | 3.0 | PASS |
| text on grape fill | `#FFFFFF` | `#7C4DEF` | 5.04 | 4.5 | PASS |
| grape hero title (large) on fill | `#FFFFFF` | `#7C4DEF` | 5.04 | 3.0 | PASS |
| text on pink fill | `#1A1714` | `#FF5DA2` | 6.24 | 4.5 | PASS |
| pink hero title (large) on fill | `#1A1714` | `#FF5DA2` | 6.24 | 3.0 | PASS |
| text on teal fill | `#1A1714` | `#13B6C9` | 7.28 | 4.5 | PASS |
| teal hero title (large) on fill | `#1A1714` | `#13B6C9` | 7.28 | 3.0 | PASS |
| coral as text on surface | `#FF8A85` | `#3A342E` | 5.39 | 4.5 | PASS |
| coral as text on bg | `#FF8A85` | `#2A2521` | 6.66 | 4.5 | PASS |
| blue as text on surface | `#93AAFF` | `#3A342E` | 5.52 | 4.5 | PASS |
| blue as text on bg | `#93AAFF` | `#2A2521` | 6.81 | 4.5 | PASS |
| yellow as text on surface | `#FFD266` | `#3A342E` | 8.57 | 4.5 | PASS |
| yellow as text on bg | `#FFD266` | `#2A2521` | 10.59 | 4.5 | PASS |
| mint as text on surface | `#5FDDA6` | `#3A342E` | 7.24 | 4.5 | PASS |
| mint as text on bg | `#5FDDA6` | `#2A2521` | 8.94 | 4.5 | PASS |
| grape as text on surface | `#BBA1FF` | `#3A342E` | 5.64 | 4.5 | PASS |
| grape as text on bg | `#BBA1FF` | `#2A2521` | 6.97 | 4.5 | PASS |
| pink as text on surface | `#FF8FBF` | `#3A342E` | 5.81 | 4.5 | PASS |
| pink as text on bg | `#FF8FBF` | `#2A2521` | 7.17 | 4.5 | PASS |
| teal as text on surface | `#4FD3E2` | `#3A342E` | 6.87 | 4.5 | PASS |
| teal as text on bg | `#4FD3E2` | `#2A2521` | 8.48 | 4.5 | PASS |
| link (blue text) on bgDeep reveal | `#93AAFF` | `#1E1A17` | 7.76 | 4.5 | PASS |
| correct label text on surface | `#5FDDA6` | `#3A342E` | 7.24 | 4.5 | PASS |
| label on ink button (Next) | `#1A1714` | `#F7EFE2` | 15.64 | 4.5 | PASS |
| ink on grape 18% tint | `#F7EFE2` | `#463851` | 9.46 | 4.5 | PASS |
| inkSoft label on grape tint | `#C8BDAE` | `#463851` | 5.83 | 4.5 | PASS |
| ink on blue 18% tint | `#F7EFE2` | `#383B54` | 9.57 | 4.5 | PASS |
| inkSoft label on blue tint | `#C8BDAE` | `#383B54` | 5.90 | 4.5 | PASS |
| ink on mint 18% tint | `#F7EFE2` | `#384F3F` | 7.80 | 4.5 | PASS |
| inkSoft label on mint tint | `#C8BDAE` | `#384F3F` | 4.81 | 4.5 | PASS |
| card edge: border vs bg | `#E6DCCB` | `#2A2521` | 11.17 | 3.0 | PASS |
| card edge: border vs surface | `#E6DCCB` | `#3A342E` | 9.04 | 3.0 | PASS |
| hard shadow vs bg | `#080706` | `#2A2521` | 1.33 | - | n/a |
| surface vs bg (fill step) | `#3A342E` | `#2A2521` | 1.24 | - | n/a |
| coral fill edge vs bg | `#FF5C5C` | `#2A2521` | 5.01 | - | n/a |
| blue fill edge vs bg | `#2D5BFF` | `#2A2521` | 2.93 | - | n/a |
| yellow fill edge vs bg | `#FFC93C` | `#2A2521` | 9.87 | - | n/a |
| mint fill edge vs bg | `#2FCB8A` | `#2A2521` | 7.24 | - | n/a |
| grape fill edge vs bg | `#7C4DEF` | `#2A2521` | 3.01 | - | n/a |
| pink fill edge vs bg | `#FF5DA2` | `#2A2521` | 5.30 | - | n/a |
| teal fill edge vs bg | `#13B6C9` | `#2A2521` | 6.18 | - | n/a |
| border vs coral fill (die-cut on hero) | `#E6DCCB` | `#FF5C5C` | 2.23 | - | n/a |

#### Dark B Negative

| Pairing | FG | BG | Ratio | Need | Result |
|---|---|---|---|---|---|
| ink on bg | `#F7EFE2` | `#13110F` | 16.51 | 4.5 | PASS |
| ink on surface | `#F7EFE2` | `#1F1B18` | 14.98 | 4.5 | PASS |
| ink on bgDeep | `#F7EFE2` | `#0B0A09` | 17.33 | 4.5 | PASS |
| ink on surfaceRaised | `#F7EFE2` | `#2A2520` | 13.30 | 4.5 | PASS |
| inkSoft on bg | `#B9AE9F` | `#13110F` | 8.63 | 4.5 | PASS |
| inkSoft on surface | `#B9AE9F` | `#1F1B18` | 7.83 | 4.5 | PASS |
| inkSoft on bgDeep | `#B9AE9F` | `#0B0A09` | 9.06 | 4.5 | PASS |
| text on coral fill | `#1A1714` | `#FF5C5C` | 5.90 | 4.5 | PASS |
| coral hero title (large) on fill | `#1A1714` | `#FF5C5C` | 5.90 | 3.0 | PASS |
| text on blue fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 4.5 | PASS |
| blue hero title (large) on fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 3.0 | PASS |
| text on yellow fill | `#1A1714` | `#FFC93C` | 11.62 | 4.5 | PASS |
| yellow hero title (large) on fill | `#1A1714` | `#FFC93C` | 11.62 | 3.0 | PASS |
| text on mint fill | `#1A1714` | `#2FCB8A` | 8.52 | 4.5 | PASS |
| mint hero title (large) on fill | `#1A1714` | `#2FCB8A` | 8.52 | 3.0 | PASS |
| text on grape fill | `#FFFFFF` | `#7C4DEF` | 5.04 | 4.5 | PASS |
| grape hero title (large) on fill | `#FFFFFF` | `#7C4DEF` | 5.04 | 3.0 | PASS |
| text on pink fill | `#1A1714` | `#FF5DA2` | 6.24 | 4.5 | PASS |
| pink hero title (large) on fill | `#1A1714` | `#FF5DA2` | 6.24 | 3.0 | PASS |
| text on teal fill | `#1A1714` | `#13B6C9` | 7.28 | 4.5 | PASS |
| teal hero title (large) on fill | `#1A1714` | `#13B6C9` | 7.28 | 3.0 | PASS |
| coral as text on surface | `#FF8A85` | `#1F1B18` | 7.51 | 4.5 | PASS |
| coral as text on bg | `#FF8A85` | `#13110F` | 8.28 | 4.5 | PASS |
| blue as text on surface | `#93AAFF` | `#1F1B18` | 7.68 | 4.5 | PASS |
| blue as text on bg | `#93AAFF` | `#13110F` | 8.46 | 4.5 | PASS |
| yellow as text on surface | `#FFD266` | `#1F1B18` | 11.94 | 4.5 | PASS |
| yellow as text on bg | `#FFD266` | `#13110F` | 13.15 | 4.5 | PASS |
| mint as text on surface | `#5FDDA6` | `#1F1B18` | 10.08 | 4.5 | PASS |
| mint as text on bg | `#5FDDA6` | `#13110F` | 11.11 | 4.5 | PASS |
| grape as text on surface | `#BBA1FF` | `#1F1B18` | 7.86 | 4.5 | PASS |
| grape as text on bg | `#BBA1FF` | `#13110F` | 8.66 | 4.5 | PASS |
| pink as text on surface | `#FF8FBF` | `#1F1B18` | 8.09 | 4.5 | PASS |
| pink as text on bg | `#FF8FBF` | `#13110F` | 8.91 | 4.5 | PASS |
| teal as text on surface | `#4FD3E2` | `#1F1B18` | 9.57 | 4.5 | PASS |
| teal as text on bg | `#4FD3E2` | `#13110F` | 10.54 | 4.5 | PASS |
| link (blue text) on bgDeep reveal | `#93AAFF` | `#0B0A09` | 8.89 | 4.5 | PASS |
| correct label text on surface | `#5FDDA6` | `#1F1B18` | 10.08 | 4.5 | PASS |
| label on ink button (Next) | `#1A1714` | `#F7EFE2` | 15.64 | 4.5 | PASS |
| ink on grape 18% tint | `#F7EFE2` | `#30243F` | 12.69 | 4.5 | PASS |
| inkSoft label on grape tint | `#B9AE9F` | `#30243F` | 6.63 | 4.5 | PASS |
| ink on blue 18% tint | `#F7EFE2` | `#222742` | 12.81 | 4.5 | PASS |
| inkSoft label on blue tint | `#B9AE9F` | `#222742` | 6.69 | 4.5 | PASS |
| ink on mint 18% tint | `#F7EFE2` | `#223B2D` | 10.63 | 4.5 | PASS |
| inkSoft label on mint tint | `#B9AE9F` | `#223B2D` | 5.55 | 4.5 | PASS |
| card edge: border vs bg | `#F2E8D7` | `#13110F` | 15.52 | 3.0 | PASS |
| card edge: border vs surface | `#F2E8D7` | `#1F1B18` | 14.08 | 3.0 | PASS |
| hard shadow vs bg | `#F2E8D7` | `#13110F` | 15.52 | - | n/a |
| surface vs bg (fill step) | `#1F1B18` | `#13110F` | 1.10 | - | n/a |
| coral fill edge vs bg | `#FF5C5C` | `#13110F` | 6.22 | - | n/a |
| blue fill edge vs bg | `#2D5BFF` | `#13110F` | 3.63 | - | n/a |
| yellow fill edge vs bg | `#FFC93C` | `#13110F` | 12.26 | - | n/a |
| mint fill edge vs bg | `#2FCB8A` | `#13110F` | 9.00 | - | n/a |
| grape fill edge vs bg | `#7C4DEF` | `#13110F` | 3.74 | - | n/a |
| pink fill edge vs bg | `#FF5DA2` | `#13110F` | 6.58 | - | n/a |
| teal fill edge vs bg | `#13B6C9` | `#13110F` | 7.68 | - | n/a |
| border vs coral fill (die-cut on hero) | `#F2E8D7` | `#FF5C5C` | 2.49 | - | n/a |

#### Dark C Color slab

| Pairing | FG | BG | Ratio | Need | Result |
|---|---|---|---|---|---|
| ink on bg | `#F7EFE2` | `#1C1916` | 15.33 | 4.5 | PASS |
| ink on surface | `#F7EFE2` | `#2D2824` | 12.77 | 4.5 | PASS |
| ink on bgDeep | `#F7EFE2` | `#141210` | 16.37 | 4.5 | PASS |
| ink on surfaceRaised | `#F7EFE2` | `#38322C` | 11.08 | 4.5 | PASS |
| inkSoft on bg | `#BDB2A3` | `#1C1916` | 8.38 | 4.5 | PASS |
| inkSoft on surface | `#BDB2A3` | `#2D2824` | 6.98 | 4.5 | PASS |
| inkSoft on bgDeep | `#BDB2A3` | `#141210` | 8.95 | 4.5 | PASS |
| text on coral fill | `#1A1714` | `#FF5C5C` | 5.90 | 4.5 | PASS |
| coral hero title (large) on fill | `#1A1714` | `#FF5C5C` | 5.90 | 3.0 | PASS |
| text on blue fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 4.5 | PASS |
| blue hero title (large) on fill | `#FFFFFF` | `#2D5BFF` | 5.18 | 3.0 | PASS |
| text on yellow fill | `#1A1714` | `#FFC93C` | 11.62 | 4.5 | PASS |
| yellow hero title (large) on fill | `#1A1714` | `#FFC93C` | 11.62 | 3.0 | PASS |
| text on mint fill | `#1A1714` | `#2FCB8A` | 8.52 | 4.5 | PASS |
| mint hero title (large) on fill | `#1A1714` | `#2FCB8A` | 8.52 | 3.0 | PASS |
| text on grape fill | `#FFFFFF` | `#7C4DEF` | 5.04 | 4.5 | PASS |
| grape hero title (large) on fill | `#FFFFFF` | `#7C4DEF` | 5.04 | 3.0 | PASS |
| text on pink fill | `#1A1714` | `#FF5DA2` | 6.24 | 4.5 | PASS |
| pink hero title (large) on fill | `#1A1714` | `#FF5DA2` | 6.24 | 3.0 | PASS |
| text on teal fill | `#1A1714` | `#13B6C9` | 7.28 | 4.5 | PASS |
| teal hero title (large) on fill | `#1A1714` | `#13B6C9` | 7.28 | 3.0 | PASS |
| coral as text on surface | `#FF8A85` | `#2D2824` | 6.40 | 4.5 | PASS |
| coral as text on bg | `#FF8A85` | `#1C1916` | 7.69 | 4.5 | PASS |
| blue as text on surface | `#93AAFF` | `#2D2824` | 6.55 | 4.5 | PASS |
| blue as text on bg | `#93AAFF` | `#1C1916` | 7.86 | 4.5 | PASS |
| yellow as text on surface | `#FFD266` | `#2D2824` | 10.18 | 4.5 | PASS |
| yellow as text on bg | `#FFD266` | `#1C1916` | 12.22 | 4.5 | PASS |
| mint as text on surface | `#5FDDA6` | `#2D2824` | 8.59 | 4.5 | PASS |
| mint as text on bg | `#5FDDA6` | `#1C1916` | 10.32 | 4.5 | PASS |
| grape as text on surface | `#BBA1FF` | `#2D2824` | 6.70 | 4.5 | PASS |
| grape as text on bg | `#BBA1FF` | `#1C1916` | 8.05 | 4.5 | PASS |
| pink as text on surface | `#FF8FBF` | `#2D2824` | 6.90 | 4.5 | PASS |
| pink as text on bg | `#FF8FBF` | `#1C1916` | 8.28 | 4.5 | PASS |
| teal as text on surface | `#4FD3E2` | `#2D2824` | 8.16 | 4.5 | PASS |
| teal as text on bg | `#4FD3E2` | `#1C1916` | 9.79 | 4.5 | PASS |
| link (blue text) on bgDeep reveal | `#93AAFF` | `#141210` | 8.40 | 4.5 | PASS |
| correct label text on surface | `#5FDDA6` | `#2D2824` | 8.59 | 4.5 | PASS |
| label on ink button (Next) | `#1A1714` | `#F7EFE2` | 15.64 | 4.5 | PASS |
| ink on grape 18% tint | `#F7EFE2` | `#3B2F49` | 10.90 | 4.5 | PASS |
| inkSoft label on grape tint | `#BDB2A3` | `#3B2F49` | 5.96 | 4.5 | PASS |
| ink on blue 18% tint | `#F7EFE2` | `#2D314B` | 11.13 | 4.5 | PASS |
| inkSoft label on blue tint | `#BDB2A3` | `#2D314B` | 6.09 | 4.5 | PASS |
| ink on mint 18% tint | `#F7EFE2` | `#2D4536` | 9.13 | 4.5 | PASS |
| inkSoft label on mint tint | `#BDB2A3` | `#2D4536` | 4.99 | 4.5 | PASS |
| card edge: border vs bg | `#4D453D` | `#1C1916` | 1.86 | 3.0 | FAIL |
| card edge: border vs surface | `#4D453D` | `#2D2824` | 1.55 | 3.0 | FAIL |
| hard shadow vs bg | `#C4473F` | `#1C1916` | 3.60 | - | n/a |
| surface vs bg (fill step) | `#2D2824` | `#1C1916` | 1.20 | - | n/a |
| coral fill edge vs bg | `#FF5C5C` | `#1C1916` | 5.78 | - | n/a |
| blue fill edge vs bg | `#2D5BFF` | `#1C1916` | 3.38 | - | n/a |
| yellow fill edge vs bg | `#FFC93C` | `#1C1916` | 11.39 | - | n/a |
| mint fill edge vs bg | `#2FCB8A` | `#1C1916` | 8.36 | - | n/a |
| grape fill edge vs bg | `#7C4DEF` | `#1C1916` | 3.47 | - | n/a |
| pink fill edge vs bg | `#FF5DA2` | `#1C1916` | 6.12 | - | n/a |
| teal fill edge vs bg | `#13B6C9` | `#1C1916` | 7.14 | - | n/a |
| border vs coral fill (die-cut on hero) | `#4D453D` | `#FF5C5C` | 3.11 | - | n/a |


```
FAILURES
  Light (shipped): text on coral fill 3.03; text on grape fill 4.23; text on pink fill 2.86; pink hero title (large) on fill 2.86; text on teal fill 2.45; teal hero title (large) on fill 2.45; coral as text on surface 3.03; coral as text on bg 2.74; grape as text on surface 4.23; grape as text on bg 3.84; pink as text on surface 2.86; pink as text on bg 2.59; teal as text on surface 2.45; teal as text on bg 2.22; link (blue text) on bgDeep reveal 4.23; correct label text on surface 3.41; web .opt.correct / .traj.up: white on mint 2.09; web .ans: mint text on surface 2.09; Windows BrandPrimary #FF5C35 + white 3.07
  Dark C Color slab: card edge: border vs bg 1.86; card edge: border vs surface 1.55
```
