# Design pass, January 2027

A plan for one builder, in order. It covers function, parity, and interface on web, iPhone, iPad,
iPhone Duo, Apple TV, Mac, Android phone, tablet, and TV, and Windows.

**Start from PR #98.** It is open and clean, and every line number here is from its head (`61f8b05c`).
Merge it first. It already fixes, and this plan does not repeat: sheets on paper, light lists on paper
(iOS 9.7), won duels in mint, number separators on Apple, Android, and web, "Resets tonight", the daily
board's day in words, the round count said once, Android TV's safe area and drag handle, hosting in a
short Android window, the Mac sheet controls, the Marathon digits, "It's a tie!", and the Windows
Marathon bars.

**What was looked at.** About 65 pictures at full size and the rest in contact sheets, plus the code
behind each finding. Several pictures are older than #98, so retake a screen before judging it.

**Steps marked P1 change what a person can do or find first. P2 fixes a screen's main job. P3 is parity
and fit. P4 is words and color.** Ship each numbered step as its own pull request, or group steps that
touch the same file. Each has a check that must be seen red before the fix.

## Decided: one primary on Windows Play

**QUICK PLAY is the only accent control on Windows Play. The Daily stops holding a button and becomes
one.** The app's own rules settle it:

- R-HOME-1 (iOS-DESIGN 5.1, Decision 036): "Home is ONE primary action. The fixed order is: header →
  Quick Play hero (the single primary CTA) …"
- R-HOME-1a (5.2): "The hero is exactly one `Button`, no embedded second tap target."
- WINDOWS-DESIGN 5.5: "an accent button never sits on an accent surface … This applies to EVERY accent
  surface." The Daily card is yellow with a coral button on it.
- Ledger W13 already found two coral bands on Play. Its fix made the card yellow and left the coral
  button, and the comment in `DailyUi.cs` calls that button "the page's single primary". It is the second.

iPhone, iPad, Android, Mac, and web already draw the Daily as one whole-card button.

## Two rules for every step

1. **One new check file, grown step by step:** `tools/test_design_rules.py`, a source scan with a
   negative control for each rule (it edits a copy of the file to break the rule and asserts the scan
   fails). Add it to `tools/preflight.json` beside "No Apple TV text under 23 pt" and to
   `.github/workflows/` in the same place. Steps below say which rule each one adds. It proves the code
   keeps a rule; it does not prove a screen looks right, so each step also names the picture to retake.
2. **Never answer a finding with a line that explains, or by enlarging a lesser control.**

---

# P1. What a person meets first

## 1. Windows Play is a home, not a settings page

**Finding.** Play shows two coral buttons, a category box, a coverage note, a whole Trivia Night form
(category, two checkboxes, a name field, presets), four CPU buttons, and every mode. Category and modes
appear again in Customize. R-HOME-1: "Mode and category pickers live behind the Customize sheet, never on
Home."

**Files.** `windows/Tidbits.App/Views/PlayView.axaml`, `PlayView.axaml.cs`, `DailyUi.cs`,
`DailyArchiveDialog.cs`; new `NightSetupDialog.cs` and `MultiplayerDialog.cs` in the same folder.

**Build.** In this order, top to bottom (left column, then right, in the existing `HomeColumns`):

1. QUICK PLAY: unchanged, except delete the line "Jump straight into a round". Its second line already
   says what it plays.
2. Surprise me, Customize.
3. JOIN A GAME.
4. Saved mixes (`PresetsPanel`), only when there are any.
5. DAILY TIDBIT: a `Button` with the `pop` look and yellow fill, sun symbol, title "DAILY TIDBIT", and
   one line: "{n}-day streak" when there is one, else "7 questions, the same for everyone". Chevron at
   the right. Played today: the line is "{correct}/{total} · {score}" and it opens today's board.
   "Previous Tidbits" stays a link under it.
6. TRIVIA NIGHT: the same card in mint (step 2). Opens `NightSetupDialog`: presets, category, speed
   bonus, "I'll play too" with the name field shown only when it is on. Move the existing controls and
   handlers; do not rewrite them. The dialog's primary button is "Start the night".
7. "More ways to play": two tiles, Pass & Play and Online Multiplayer. Online Multiplayer opens
   `MultiplayerDialog`: Quick Match first, then the four CPU opponents.
8. The Tidbits Club row, unchanged.

Delete `CategoryPicker`, `CoverageNote`, `ModesPanel`, and `VersusPanel` from Play. Quick Play uses the
last game played, as `QuickPlayTarget` already says; Surprise picks from all categories. The coverage note
moves into Customize, under its category box. In Customize, modes stay checkboxes, Mixed Bag is the
default, and the primary button is off until one mode is checked (today "Play mix" with none checked
closes the dialog and does nothing).

In `DailyUi.BuildRow`, split the two jobs: `BuildHero(...)` returns the button above;
`BuildRow(...)` serves only the archive, where each day's "Play" becomes `Classes="link"`. Thirteen coral
buttons in one list is thirteen primaries. Do the same on iPhone at `HomeView.swift:789`
(`.borderedProminent` coral becomes `.buttonStyle(.borderless)` in `blueText`).

One corner radius: give the hero, Join, Daily, and Night cards the `pop` class. Today they are 4, 12, and
pop.

**Check.** New `windows/Tidbits.HeadlessTests/PlayOnePrimaryTest.cs`: show `PlayView` with a fresh Daily,
walk the visible tree of `Landing`, and assert exactly one `Button` has the `accent` class and it is Quick
Play; assert no `ComboBox`, `CheckBox`, or `TextBox` is in the tree; assert pressing the Daily card raises
the play action. Red today on all three. Retake PlayView at 900 and 1366 wide.

**Skills.** app-platforms:windows-production-gotchas, app-method:mobile-first-density-design.

## 2. Trivia Night is mint on every Home

**Finding.** iPhone, iPad, Duo, Android, and web draw Trivia Night in the same coral as Quick Play, so Home
has two cards of equal weight. The Mac fixed this (ledger M5: "a second coral card gave the page two
primaries"). Apple TV is already right: its Night panel is neutral.

**Files.** `TidbitsTrivia/iOS/Views/HomeView.swift` (`TriviaNightCard`, from line 800),
`android/.../ui/AppRoot.kt:558`, `css/styles.css:128` and the mint list at 142.

**Build.** iOS: `Pop.coral` and `Palette.coral` become `Pop.mint` and `Palette.mint` in that card only.
"Start a night" inside the sheet stays coral: it is that sheet's primary. Android: `Pops.coral` to
`Pops.mint`; `popTitle` and `popBody` follow the fill. Web: move `.banner.night-banner-cta` from the coral
selector to the mint one.

**Rule.** R-HOME-1. Mint means "correct" inside a game (iOS 9.2), and Home has no answers on it, so the
Mac's choice holds.

**Check.** `test_design_rules.py`: each platform's Home source has one coral card fill. Name the exact
block per platform (iOS `HomeView` from `QuickPlayHero` to `TidbitsClubRow`, skipping `NightEntrySheet` and
`CustomizeSheet`). Negative control: put coral back. Update any Home baseline. Retake Home on iPhone, iPad,
Duo, Android phone, tablet, and TV, and the web page at both widths.

**Skills.** app-platforms:cross-platform-parity-discipline, app-platforms:web-platform-patterns.

## 3. Android sheets open all the way

**Finding.** Every sheet opens half height where the window is short (a phone on its side, every TV), so
Customize shows its title and two chips, and Start is out of sight. On a TV there is no drag to open it.

**Files.** `AppRoot.kt` lines 949, 990, 1027, 2247, 2267, 2282, 2309, 2443, 2561; `Versus.kt:113`; the
helper goes beside `sheetHandle()` in `TvFocus.kt:131`.

**Build.** Add `TidbitsSheet(onDismiss, content)`, which calls `ModalBottomSheet` with
`rememberModalBottomSheetState(skipPartiallyExpanded = true)`, `sheetHandle()`, and
`contentWindowInsets` from the safe area. All ten callers use it. Sheets with one main action (Customize's
Start, Night setup's Start) put that button in a row pinned under the scrolling content, not at its end.

**Rule.** ANDROID-DESIGN 3.6 makes the sheet the home of the pickers; iOS 13.6: "A short window keeps the
decision on the first screen."

**Check.** `test_design_rules.py`: `ModalBottomSheet(` appears once in the Android app, in the helper.
Negative control: add a second. Retake Customize on a phone on its side and on a TV: Start must be in the
picture.

**Skills.** app-platforms:android-production-gotchas, app-tv:androidtv-compose-focus.

## 4. Web dialogs keep their buttons in sight

**Finding.** Customize at 375 wide shows modes and categories and no way to start. Trivia Night loses its
buttons at 375 and cuts them at 1440 by 900. Nothing shows there is more below.

**Files.** `css/styles.css` 523 to 546, `js/app.js` 455 to 520 and the Marathon and records dialogs.

**Build.** `.night-actions` becomes `position: sticky; bottom: 0`, with the dialog's background, its own
top border, and `margin: 0 -20px -20px; padding: 12px 20px calc(12px + env(safe-area-inset-bottom))`. Give
every dialog that has a primary this footer. Where a dialog has both an X and a Close, Cancel, or Done,
keep the X and drop the word, except the quit question, which keeps "Keep playing" and "Quit" and loses
the X.

**Rule.** iOS 13.6, as above, and WEB-DESIGN's mobile-first rule (375 before 1440).

**Check.** Extend `tools/test_web_a11y.py`: at 375x812 and 1440x900, open each dialog and assert its
primary button's box is inside the window without scrolling. Red today for Customize and Trivia Night.

**Skills.** app-platforms:web-platform-patterns.

## 5. A Windows game takes the window, and says where you are

**Finding.** During a game the navigation list stays at the left, and one click leaves the game with no
question. The header says "Score", "Streak", and seconds. It does not say which question this is, its
subject, or how to stop. Every other platform does.

**Rule.** WINDOWS-DESIGN 3.1: "The game replaces the shell content while playing (Esc / a Quit affordance
returns)." 2.3: host mode "REPLACES the window content … never an overlay over the nav". 3.2: "Esc does NOT
quit a game in progress … Done and the menu do." (3.1 and 3.2 disagree about Esc. 3.2 is the later and the
safer one: fix 3.1's words.)

**Files.** New `windows/Tidbits.App/Services/Stage.cs`; `MainWindow.axaml(.cs)`; `GameView.axaml(.cs)`;
`GameViewModel.cs`; the hosts in `PlayView`, `CreateView`, `PartyView`, `LeaderboardView`, `RecordsView`.

**Build.**
- `Stage` is static: `Enter()`, `Leave()`, `bool On`, `event Action Changed`. It counts, so a nested host
  cannot end it early. `GameView`, `VersusView`, `LiveCockpitView`, and the Quick Match view call `Enter`
  when attached to the visual tree and `Leave` when detached, so no host has to remember.
- `MainWindow` answers `Changed` by setting `Nav.IsPaneVisible = !Stage.On` and
  `Nav.IsPaneToggleButtonVisible = !Stage.On`. If the compact strip still shows, also set
  `PaneDisplayMode` to `LeftMinimal` while on, and back to `Auto` after. The menu bar stays.
- `GameHeader` becomes two rows. Row one: a Quit button (Cancel symbol, accessible name "Quit game"),
  "3 of 10" from `Engine.Index + 1` and `Engine.Questions.Count`, streak, score. Row two: a thin clock bar
  from `Engine.Remaining / Engine.DisplayClockBudget` in the mode's color, coral at five seconds or less,
  with the seconds at its right. Marathon keeps its own label; Survival shows the number only.
- Quit asks "Quit this round?" with "Keep playing" and "Quit" once an answer is in, as on the phone.
- The question sits on a `card` with the subject above it in the subject's color, as
  `GameComponents.swift` `QuestionCard` does. Prompt at `Fs30` when the window is 900 or wider, else `Fs24`.
- Settings: when the Settings page shows, the navigation marks Settings, not Play (`MainWindow.axaml.cs`
  near 224: set `SelectedItem` to the settings item when the page is opened from the menu).

**Check.** New `GameStageTest.cs`: show `MainWindow`, start a Classic game from Play, and assert no
`FANavigationViewItem` is effectively visible; that a text "1 of 10" and a button named "Quit game" are;
and that after Quit the items are back. Red today. Extend `AccessibleNamesTest` with the Quit button.

**Skills.** app-platforms:windows-production-gotchas.

## 6. The Windows cockpit puts the question first

**Finding.** The night's title is larger than the question. Standings hold a name and seven buttons in
260 px beside an empty middle. Lock is drawn as an X. Notes use a pencil and a speech emoji. The host
cannot see which answer is right before pressing Reveal; on the Mac it is mint.

**Rule.** WINDOWS-DESIGN 5.8: "The hero is the CONTENT. On the cockpit the question is the largest thing on
screen … No thin strip of standings beside acres of empty middle … Icons are `FASymbolIcon`, never text
glyphs or emoji."

**Files.** `LiveCockpitView.axaml`, `LiveCockpitView.axaml.cs`.

**Build.**
- Title: `caption` weight, on one line with the code and player count. Question: `view-heading`. The code
  comment at line 91 says this size once pushed the options off, which was true with the title and a
  full-height standings strip above it; the header row now gives back that room, and the question and
  options sit in a `ScrollViewer` with the prompt's maximum at `Fs30`.
- Body columns `*,260` become `3*,2*` with `MinWidth="320"` on the second. A team row is name and score
  with − and + ; Joker, Rename, Hide, and Remove go in one "More" flyout on the row (and on right click).
- Options: the right one has the mint tint and a check for the host from the start, with no caption, as on
  the Mac. The projector is untouched.
- Lock uses the `Lock` symbol if FluentAvalonia 3 has it, else `ProtectedDocument`. Reveal is the one
  accented command; after Reveal, Next is.
- Notes use the `Edit` and `Comment` symbols.

**Check.** Extend `LiveCockpitSnapshot.cs`: at 1280x720 with a 120-character question and eight teams,
assert the prompt's font size is the largest in the view, all four options are inside the window, and no
team row's buttons are clipped. Extend `test_design_rules.py`: no emoji in `.axaml`, `.axaml.cs`, or C#
view files. Negative control for each.

**Skills.** app-platforms:windows-production-gotchas.

## 7. One door to Tidbits Club

**Finding.** Profile on iPhone and iPad (`ProfileView.swift:32`), Profile on Android (`Profile.kt:123`), and
Settings on Windows (`SettingsView.axaml` near 71) each have their own Join Tidbits Club. On Android, Link
Wall for someone who has not joined is a page of its own with the same pitch twice. Shown to three
newcomers, they took it for an offer and not a puzzle.

**Rule.** R-CLUB-1 (5.2a): "The app shows AT MOST ONE Club entry point, and it lives on Home." 5.2b: "No
other surface may present the paywall, show a 'Club' badge, or gate a tap behind an upsell."

**Build.** Delete the three controls. Members manage a plan from the Club hub: if the Windows Settings row
is the only way there to manage one, move "Manage plan" and "Restore purchases" to `ClubHub`. On Android,
every `!Entitlement.isClub ->` branch (`LinkWallScreen`, `KnowledgeAtlasScreen`, `StoryArchiveScreen`,
`ExpeditionsHubScreen`, Marathon) shows `ClubPaywallScreen` itself, and the per-feature pitches
(`LinkWallPaywall` and its siblings) are deleted.

Windows paywall (`ClubPaywallUi.cs`): list the six extras iPhone lists (`ClubFeature.allCases`), in that order.
"Ranked Seasons" is not one of them and the board is free. Remove the inner `ScrollViewer` (two scroll bars
show, one on top of the cards). Put the price and Join under the title, before the list; Restore purchases
goes last. Newcomers started with Restore because nothing else looked like a way in.

Stamp R-CLUB-1 into `docs/WEB-DESIGN.md`, `docs/ANDROID-DESIGN.md`, and `docs/WINDOWS-DESIGN.md`. It is in
the iOS, Mac, and TV documents only.

**Check.** `test_design_rules.py`: "Join Tidbits Club" and its opener appear only in each platform's Home
and Club files. Negative control: add one to Profile. `ClubPaywallTests.cs`: the six titles equal
`ClubFeature`'s, read from the Swift file; one `ScrollViewer` in the dialog.

**Skills.** app-platforms:cross-platform-parity-discipline, app-platforms:windows-production-gotchas.

---

# P2. Each screen's main job

## 8. Records: rows that open look like it, and the full list is light

**Finding.** Game rows open a game, and say so in a sentence ("tap one to see the questions") where a
chevron belongs. All games is a wall of outlined, shadowed cards. On Windows, game rows do nothing, and a
profile card, a slogan, and a sign-in banner come before the streak.

**Rule.** R-REC-1, 5.5: "A row that opens detail carries a chevron; a row that does nothing carries none."
5.6: "The full-history sheet is a light list, not a wall of cards … no per-row hard shadow."
WINDOWS-DESIGN 4.1 applies both to Windows.

**Files.** iOS `RecordsView.swift` 115 to 133, 370, 533; `RecordsView_macOS.swift` (rows, 441);
`AppRoot.kt` 2178, 2308; `js/app.js` 2010, 2142 to 2171; `RecordsView.axaml` 76 to 98 and its top.

**Build.**
- `GameHistoryRow` gains `card: Bool = true`. In All games it is false: no card, 12 pt padding, a divider
  between rows, paper behind (iOS 9.7). Both forms end in a chevron. Same on Android, Mac, and web.
- Delete "Your latest rounds …", "Newest first …", and "Tap a mode to scroll your previous attempts."
- The dots keep their subject colors. `AnswerStrip`'s comment shows it is on purpose.
- Windows: order is streak, stats, games, then the rest. The profile card shrinks to one row at the end of
  the page; "Compete against your past self." goes; the sign-in banner goes under the stats (4.2 keeps it).
  Each game row becomes a `Button` with a chevron that opens the answer recap the results page already
  draws; an old game with no answers stays a plain row with no chevron.
- One accuracy. Records truncates (`Int(x * 100)`, `RecordsView.swift:107`) and counts this device; Profile
  counts the account. The pictures read 77% and 75%, which the invented data may explain, but the two can
  differ for a real person. Round both with one shared function, and when signed in, both read the
  account's numbers. Android's integer division (`Profile.kt`) rounds too.

**Check.** A Core test that the one accuracy function returns 78 for 7 of 9 (77 today) and is the only caller's
source (the scan fails on `Int(` times 100 in Records or Profile). Windows `RecordsRowsTest.cs`: a seeded
game's row is a button, and pressing it shows its questions; the streak's top is above every other block's.
Retake Records, All games, and the recap everywhere.

**Skills.** app-method:mobile-first-density-design, app-platforms:windows-production-gotchas.

## 9. One way to hand in an answer

**Finding.** The button that hands in an answer is "Submit", "Submit Order", "Lock In", or "Done", in
coral, mint, blue, yellow, or purple, depending on the question and the platform. It is the most pressed
control after the answers themselves.

**Rule.** iOS 6.3: "Each question shape has ONE canonical render." 9.2 keeps mint and coral for right and
wrong inside a game.

**Build.** The word is **Submit** everywhere, including Order, Closest, Link Wall, and Live. The look is
the platform's ink button (dark fill, light text; light fill in dark mode), full width on a phone, sized to
its words on Mac, Windows, and web, and off until there is something to hand in. Mode color stays on the
clock bar and the mode symbol. Files: `GamePlayView.swift` 350, 476, 548, 583; `GameView_tvOS.swift` 419,
479, 543, 602; the Mac twin; `AppRoot.kt` 1610, 1839, 1863, 1886; `LinkWall.kt:333`; `LiveRoom.kt`;
`LiveAnswerViews.swift:169`; `LinkWallView*.swift`; `GameView.axaml.cs:541`; `js/app.js` (`.order-submit`,
`.closest-lock`, and siblings; remove them from the blue and yellow lists in `styles.css`). Add one shared
style per platform (`SubmitButtonStyle`, `SubmitButton`, `.btn-submit`) and use only that.
"Done" under Name As Many ends a round early and is a different job: it stays, as a link.

**Check.** `test_design_rules.py`: no "Lock In" or "Submit Order" in any platform's UI source, and every
"Submit" label is on the shared style.

**Skills.** app-platforms:cross-platform-parity-discipline, and the platform skill for each file.

## 10. Android: a way out of a game you can see

**Finding.** On a phone or tablet the only way to quit is the system Back. Two headers use "‹ Back" in
text; the rest use the arrow.

**Files.** `AppRoot.kt` 1456, 1494; `Versus.kt`, `OnlineMatch.kt`; every "‹ Back".

**Build.** In `PlayingScreen`'s first row, before the progress label, an `IconButton` with
`Icons.Filled.Close`, description "Quit game", hidden on TV (Back is the remote's button). It runs the same
path as Back: lift `asking` out of `QuitGuard` into a small state object both use. Keep it outside the
merged semantics block. Replace "‹ Back" with the `ArrowBack` icon button.

**Rule.** KUI:review heuristic 3, and parity: iPhone, Mac, and web each show a quit. Same verb, native
idiom.

**Check.** A Robolectric or unit test is not set up for Compose here, so: `test_design_rules.py` asserts
"Quit game" is in `PlayingScreen` and no "‹ Back" is left; the device pass presses it with one answer in
and reads "Quit this round?".

**Skills.** app-platforms:android-production-gotchas.

## 11. iPad and Apple TV use the room for the question

**Finding.** On an upright iPad the question and answers are phone-size text in the top third, above two
thirds of nothing. Apple TV does the same. Link Wall tiles on iPad too.

**Rule.** iOS 2.2a: "a stretched phone layout is the anti-pattern". 13.5 already decides the columns, so
they stay; only size changes. tvOS 4.1 sets a floor, not a target.

**Files.** `GameComponents.swift` (`QuestionCard` 14, the answer button), `GamePlayView.swift`
`pictureHeader`, `LinkWallView.swift`, `GameView_tvOS.swift`.

**Build.** With `horizontalSizeClass == .regular` and a room at least 700 pt tall: prompt 34 (now 23),
answer text 22 with a 76 pt least height, picture up to 420 pt, Link Wall tile height 110 and text 20. Two
columns shorter than 700 pt (the open Duo) keep today's sizes. Upright, place the question and answers as
one block whose top is at 12% of the free height, not glued to the clock; do it with a top padding, never a
Spacer pair (13.6). Apple TV: prompt 52, answers 38 at a 96 pt least height, in the same block.
Add the numbers to iOS-DESIGN 8 as the regular-width values of the same two levels, not new levels.

**Check.** Retake the game on iPad both ways, the Duo open and closed, and Apple TV with a picture question
and a four-line question. The last answer's bottom edge is below half of the upright iPad's height, and all
four answers and the explanation fit. Measure from the picture, before and after, and put both numbers in
the pull request. `test_tvos_type.py` still passes.

**Skills.** app-platforms:ios-production-gotchas, app-tv:tvos-platform-patterns.

## 12. Head to head: one score each, and a name

**Finding.** Your score shows twice, in the strip and in the star. On iPad the strip runs into the status
bar ("Tidbits" over "You 0"). In a duel nothing says who you are playing. On Windows, "YOU" is red as if
you were losing.

**Files.** `VersusContainerView.swift` 146, `GamePlayView.swift` (order of strip and `hud`, and the duel
container), `Versus.kt`, `OnlineMatch.kt`, `js/app.js` versus strip, `VersusView.axaml`,
`GameContainerView_macOS.swift`.

**Build.** The strip goes under the HUD, shows opponents only ("Ace Botsworth 410", with the CPU tag), and
has no band of its own. The star is your score. A duel passes the friend's name and shows "vs Ana
Whitfield" in the strip; scores stay hidden until both have played. Windows: your name in ink.

**Check.** iOS snapshot by picture; Windows `VersusHeaderTest.cs`: the score text appears once, and no name
uses `TidbitsCoralText`. Retake the versus and duel screens on iPad on its side.

**Skills.** app-platforms:ios-production-gotchas, app-platforms:windows-production-gotchas.

## 13. A night that could not open says only that

**Finding.** When the room fails to open, the host still reads "0 IN THE ROOM", "Waiting for players to
join…", two switches, and "Players scan the code" with no code on the screen.

**Files.** `NightHostView.swift` `lobby`; `NightLive.kt` `HostLobby` 45; `NightHostScreen`;
`NightView_tvOS.swift` `TVNightHostView`; `js/app.js` host lobby; the Mac twin.

**Build.** Three states. Opening: the title and a spinner, nothing else. Open: code and QR, people, options,
Start. Failed: the one-line reason and "Try again". Move `rosterCard`, `hostPlaysCard`, the speed toggle,
and the last paragraph inside `if host.isOpen`, and delete the paragraph: the card already says SCAN TO
JOIN and gives the address. Start stays off until one other person is in or "I'll play too" is on. Android:
the code is centered like iPhone's, and Start is the coral primary, not black.

**Rule.** app-method:universal-feature-states; the density rule "only essential words".

**Check.** Core test on a small `LobbyState` (opening, open, failed) derived from `isOpen` and
`openFailed`, with a table of what each shows; the scan asserts "Waiting for players" is inside the open
branch. Retake with the network off.

**Skills.** app-method:universal-feature-states, app-platforms:ios-production-gotchas,
app-platforms:android-production-gotchas.

## 14. Quick Match offers a game when it cannot match

**Finding.** Signed out of Game Center, the only control is a coral "Done", and the text sends the person
to another app. "Couldn't find a match" ends the same way.

**Files.** `QuickMatchView.swift` `authNeeded`, `failView`; `OnlineMatch.kt`; `js/app.js` quick match;
`QuickMatchView` on Windows; `TVQuickMatchContainer`.

**Build.** `authNeeded`: title "Sign in to Game Center"; if `GKLocalPlayer`'s handler gave a sign-in
screen, the primary is "Sign in" and presents it; else no sentence but "Sign in from Settings → Game
Center." Under it, "Play the CPU", which opens `BotProfile.house`. X in the corner closes. `failView`:
primary "Try again", then "Play the CPU", X to close. Same pair on every platform.

**Rule.** ten-foot-detail-design 6: "Empty and error states are doors, not dead ends."

**Check.** Scan: each Quick Match file has "Play the CPU" in its failed and signed-out branches. Device
pass with Game Center signed out reaches a CPU game in two taps.

**Skills.** app-platforms:cross-platform-multiplayer, app-method:universal-feature-states.

## 15. Today's board tells the truth and names its questions

**Finding.** The share of players beaten is said twice, and "everyone played the same set today" adds
nothing. The seven rows read "Question 1" to "Question 7", so there is nothing to learn from them. The
picture shows "100%" to someone in second place. Most of that is the invented data: `ShotsData.board` keys
its histogram 3 to 6, which are counts of right answers, and the real one (`aggregate_dailyboard.py:141`)
keys it by score. A real fault sits under it: the number rounds up, so second of 500 reads "you beat 100%".

**Files.** `DailyBoard.swift:33`, `DailyBoardContent.swift`, `DailyBoardApi.cs:44`, `DailyBoardUi.cs`,
`js/api.js` `DailyBoard.percentile`, `js/app.js:3591`, the Android board, `DailyBoardTests.cs`.

**Build.**
- Percentile keeps its strict count and rounds down. At 0, leave the line out.
- `ShotsData.board`: key the histogram by scores that agree with its top list (690, 610, 540, and below).
- One line in the score card, under the score: "You beat 95% of 48 players". Delete the big percent and
  "everyone played the same set today".
- The score card is the `surface` card, not a gray-blue tint off the palette.
- Each question row shows its question (two lines at most) from `SharedItem.question(id: board.qids[i])`,
  the mark, and "71% got it". If the question is missing, "Question 3". A row opens the same detail as
  Story detail, with a chevron.
- Your own row in the top list is marked, and added under the list with its place if you are not in it.

**Rule.** Learning charter and `SharedItemView`'s own note: the fact is the payload. The density rule
"restates what just happened" is cut.

**Check.** One table in all four languages: 498 below of 500 gives 99 (100 today), 47 of 48 gives 97 (98
today), 1900 of 2310 gives 82, nobody below gives 0, everybody below gives 100, an empty histogram gives
nothing. `Percentile_matches_the_cross_platform_reference` holds it on Windows; add the same rows beside
`DailyPickTests` on Apple, in `tools/test_web_daily.py`, and in Android's `data` tests.

**Skills.** app-platforms:cross-platform-determinism, app-platforms:cross-platform-parity-discipline.

## 16. A shared question makes sense on its own

**Finding.** "Which of these four …" is shown with an answer and no four. On iPhone, iPad, and Mac there is
nothing to do next; Android and `docs/SCREENS.md` have "Play Tidbits".

**Files.** `SharedItemView.swift`, `SharedItemView_macOS.swift`, `SharedItemScreen.kt`, `js/app.js` item
page, the Windows item dialog, `Core/Models/Question.swift:37`.

**Build.** It stays a fact, not a quiz (that is decided in `SharedItemView`'s note). When the question has
options, list them under the prompt, the right one with the mint tint and a check, and drop the separate
"ANSWER" line; else keep ANSWER. Then the story, "Read on Wikipedia", and the primary "Play Tidbits", which
closes the sheet and starts Quick Play in that question's subject. Delete `Question.shareTeaser()`: nothing
calls it and it names the wrong address (tidbits.trivia).

**Check.** Scan: "Play Tidbits" is in all five. Web test: `/item/<id>` of a multiple-choice question shows
four options and one marked.

**Skills.** app-platforms:cross-platform-parity-discipline.

## 17. Story detail finishes the story

**Finding.** No source, no way to share, "Re-ask this" as the button, and half a screen empty.

**Files.** `StoryArchiveView.swift` 176 to 235, `_macOS:206`, `_tvOS:208`, `AppRoot.kt:2440`,
`js/app.js:971`, `StoryArchiveUi.cs:179`.

**Build.** Share the body of step 16 (prompt, options, story, source) as one component per platform. Buttons:
"Ask me again" (ink, not blue: blue is links), then "Read on Wikipedia" when `sourceLink` exists; Share in
the bar with the platform's symbol, sending `https://tidbitstrivia.com/item/<id>`. Not on TV: no share
there. `label: 'Re-ask'` in the web game becomes "Ask me again". Also "favourites" becomes "favorites" in
the two accessibility labels (US English).

**Check.** Scan: no "Re-ask", no "favourites" in UI source. Web test: the detail has a source link.

**Skills.** app-platforms:cross-platform-parity-discipline.

## 18. An empty screen has a way on

**Finding.** Records with no games, Duels with no friends, Story Archive, and Marathon history say what is
missing and stop.

**Build.** One button each, in the platform's empty-state view: Records "Play a round" (Quick Play), Story
Archive "Play a round", Marathon history "Start a Marathon", and Duels "Invite a friend", with the share sheet and the app's
address. Shorten the sentence above it to one line. Files:
`RecordsView.swift:71`, `RecordsView_macOS.swift:30`, `RecordsView_tvOS.swift:87`, `AppRoot.kt:2072`,
`js/app.js:1996`, `RecordsView.axaml:49`, and the Duels, Story, and Marathon files on each.

**Check.** Web and Windows tests with an empty store assert the button and where it goes; the scan covers
the rest.

**Skills.** app-method:universal-feature-states.

## 19. Three labels that say the wrong thing

- **Knowledge Atlas:** "22/27 answered" is 22 right of 27. Write "22 of 27 right". The header already says
  12 months, so the rows do not. `KnowledgeAtlasView.swift:108`, `_macOS:113`, `_tvOS:120`,
  `AppRoot.kt:2747`, `js/app.js:840`, `KnowledgeAtlasUi.cs:109`. Header: "Right answers by subject, last 12
  months." The chevron says the row opens.
- **Link Wall:** "MISTAKES ●●●●" before the first guess reads as four made. Write "MISTAKES LEFT".
  `LinkWallView.swift:163`, `_macOS:161`, `_tvOS:176`, `LinkWall.kt:282`, `js/app.js:3289`, and Windows
  `LinkWallDialog.cs`, which shows none.
- **Printed standings** (Mac and Windows) number two teams on 42 as 1 and 2. Teams still level share a
  place: 1, 1, 3. Use the host session's `tiedGroups`, so a tie that was broken keeps its order.
  `MacLivePrint_macOS.swift:162`, `LiveCockpitView.axaml.cs` `OnPrintStandings`.

**Check.** Scan for the two old strings. `LivePrintTests` and `HostMaterialsTest`: scores 42, 42, 31 print
1, 1, 3, and a broken tie prints 1, 2, 3.

**Skills.** app-platforms:cross-platform-parity-discipline.

---

# P3. Parity and fit

## 20. Mac: Quick Match, for real

**Finding.** The Mac is the only platform that says "coming soon", in a dashed box that looks like a control
and does nothing, and on Home: "Play vs CPU now — real players soon."

**First, with any other Mac step:** delete the box (`MacVersus_macOS.swift` 26 to 36) and make the Home line
"Play the CPU" (`HomeView_macOS.swift:279`).

**Then build it.** `GameKitTransport.swift` is shared. Add `QuickMatchView_macOS.swift`: the iPhone's
`startMatch` unchanged, with `GKMatchmakerViewController` (AppKit) in an `NSViewControllerRepresentable`, or
through `GKDialogController` if the representable will not size. The Mac target already has the
Game Center entitlement. The signed-out and failed states are step 14's. Quick Match is the first row; the CPUs
follow. Home's line becomes "Real players, or the CPU".

Add a Mac column to `PARITY.md` rows 167, 168, 311, 312, and 313. They have none, which is how this stayed
out of sight.

**Check.** Scan: no "coming soon" or "players soon" in any UI source (red today, two places). Two-device
match, Mac and iPhone, before the cell reads ✅.

**Skills.** app-platforms:macos-platform-patterns, app-platforms:cross-platform-multiplayer.

## 21. Mac Leaderboard: friends, duels, and the middle of the window

**Finding.** The page is pinned to the left edge. It has no Friends section, though `PARITY.md` 312 says all
four platforms do, and no Duels. Three newcomers asked to take on a friend tapped the friend's name, where
nothing happens.

**Files.** `LeaderboardView_macOS.swift` 38, 39; new `DuelsView_macOS.swift`; `PlayerIdentityStore`.

**Build.** Center the 720 column (WINDOWS-DESIGN 5.7 and macOS 2's width rule). Friends first, ranked by
the public overall board as on iPhone, each with "Duel" at the right; a right click offers it too. "Duels"
in the toolbar, with the count of challenges waiting. Port the iPhone's `DuelsView` and its two sections
and play through `GameContainer_macOS`, like `DuelGameContainer`.

On every platform, pressing a friend's row does what "Duel" does. That is where people tapped.

**Check.** UI gallery entry for both states; a duel made on the Mac opens on an iPhone under a lease.
Rerun `purpose.py read … --screen "Leaderboard, Mac"`: today "Fix: someone who came to take them on would
not find Duel".

**Skills.** app-platforms:macos-platform-patterns, app-platforms:cross-platform-parity-discipline.

## 22. Windows: Leaderboard, Pass & Play

- **Leaderboard** (`LeaderboardView.axaml.cs`): "2026-Q2 · Overall" becomes "This season · Overall",
  under a page line with the season's name and when it resets. Port `seasonDisplay` and #98's reset line
  from `PlayerProfile.swift` 137 to 161 into `Tidbits.Core/Networking/PlayerIdentity.cs`, with their tests. Scores use `N0`. Delete the sentence "Season standings from live Tidbits
  nights at every venue."
- **Pass & Play** (`PartyView.axaml`): add questions each (3, 5, 7, 10) and category, as on iPhone. Players
  is a count with − and +, and names are optional, "Player 1" when blank.

**Check.** `LeaderboardTest.cs`: a fixed date gives the same name and reset line as the Swift test, and 2140 draws as
"2,140". `PartySetupTest.cs`: 3 questions each makes a 6-question game for two.

**Skills.** app-platforms:windows-production-gotchas.

## 23. Televisions

**Android TV** (`AppRoot.kt`, `Profile.kt`): leave out Haptics, which a TV never has; Settings content starts
at the safe area (it is at 40 px); the focused setting draws its ring on the card's own rounded shape, not a
square behind it. Results: cap the column at 1200 dp, omit Share Score, and bring Done inside the safe area.
Home: bottom padding equal to the navigation bar, so the last row can scroll clear of it. Use "Enter the
host's 4-letter code" for Join, with no QR.

**Apple TV** (`NightView_tvOS.swift` 73, `GameView_tvOS.swift`): in Night setup the two start buttons are at
the bottom edge. Make the presets 180 high (they are 240), delete the last paragraph, and use 32 spacing, so
both are inside the safe area with no scrolling. First focus goes to "Play on this TV". A chosen preset is
white with ink text, not coral. Subject label in a game uses the light text color of its pop: blue on
near-black cannot be read at ten feet. Join a game: keep the line under the title, and delete the
one under the button that says it again; "Your team name" gets a visible field, not black on black.

**Rule.** tvOS 4: 90 and 60 pt safe area, 29 pt text. cross-platform-parity: "A capability the device can
NEVER have is omitted outright." Amend R-JOIN-1: "On a device with no camera, the card gives the code only."
That covers TV, Windows, and a Mac; a Mac has a camera but no scanner here.

**Check.** `tools/tv_focus_audit.py` for the first focus in Night setup. Scan: "Haptics" sits inside a
not-TV branch. Retake Settings, Results, Home, and Customize on Android TV, and Night setup, Join, and a
game on Apple TV: nothing within 90 or 60 pt of the edge but backgrounds.

**Skills.** app-tv:tvos-platform-patterns, app-tv:androidtv-compose-focus, app-tv:ten-foot-detail-design.

## 24. Wide windows

- **iPad Create** (`CreateQuizView.swift:331`): the ideas sit in an adaptive grid, so "The Solar System"
  wraps in a narrow cell beside empty ones. Use a wrapping row (a `Layout` that flows chips at their own
  width). The left column is on purpose (line 47: it lines up with the title), so it stays. On its side
  the clock and date are white on cream; find what sets the light status bar before changing anything.
  Generate is purple; it is this screen's one primary, so it is coral (9.2).
- **Mac Live host** (`MacLiveHost_macOS.swift`): at 1024 wide, the close button and Scores are cut at the
  left and Teams at the right. Find the fixed widths whose sum passes 1024; the center takes 420 at least
  and Teams 220, and the window's least width is 960. "tap ✓" becomes "click ✓".
- **Mac Create** has no title: give the window "Create".
- **Web** at 1440: Next after an answer sits with the answer, not at the far edge; the gap above the Club
  card is 16 like the others, and its symbol is the star, not a check mark, which reads as already done.

**Check.** A Mac picture at 1024x676 and 960x640 with six teams, nothing cut. Web test: the gaps between
Home cards are equal at both widths.

**Skills.** app-platforms:ios-production-gotchas, app-platforms:macos-platform-patterns,
app-platforms:web-platform-patterns.

---

# P4. Color and words

## 25. Chosen is blue, go is coral, on is not coral

In Customize on iPhone the chosen mode is blue and the chosen subject is coral, the color of Start below
them. Night setup does it on iPhone, Apple TV, and web. **Chosen is blue** (`Pop.blue`, ink border) for
every chip and preset; a switch that is on uses the blue tint, not coral (`NightHostView` line with
`.tint(Tidbits.Palette.coral)`, and Android's switch colors); Story Archive's two chip rows match each other.
Archive's search goes in the navigation bar, where it cannot cover a row.

Android: the chosen tab's label is blue on near-black. Pass
`NavigationBarItemDefaults.colors(selectedTextColor = onSurface)` and the rail's twin at `AppRoot.kt` 411 to
425. Android Profile: Leaderboard and Duels are two coral bars; make them rows with chevrons, as on iPhone.
Expeditions on iPhone: "Play" is white on pink (`ExpeditionsView.swift:248`); use the Mac's
`CompactButtonStyle(fill: pink, textColor: Pop.pink.on)`, since D4 puts ink on a pop.

**Rule.** iOS 9.2; the density skill: "never use a brand color for content meaning".
**Check.** An Android contrast test on the scheme: selected label on `surfaceContainer` is at least 4.5:1,
both modes. Scan: `.borderedProminent` with a pop tint is gone.
**Skills.** app-method:mobile-first-density-design, app-platforms:android-production-gotchas.

## 26. Symbols, not emoji

R-ICON-1: "UI icons come from the platform icon system; emoji are content." Replace with the platform's
flame, trophy, globe, and lamp at: `HomeView.swift` 716, 729; `ResultsView.swift:152`;
`PartyContainerView.swift:236`; `VersusContainerView.swift:225`; `NightLiveContainer.swift:219`;
`GameView_macOS.swift:102`; `ContentView_tvOS.swift` 515, 516; `GameView_tvOS.swift:965`; `AppRoot.kt` 543,
550, 1990, 2082; `Onboarding.kt` 30 to 34; `LiveRoom.kt:649`; `OnlineMatch.kt:211`; `Versus.kt:252`;
`js/app.js` 567, 1506 to 1510 (onboarding's globe), and "💡 Now you know." Shared text keeps its emoji.

**Check.** The scan from step 6, widened to all platforms, with a list of the share-text functions it skips.
**Skills.** app-platforms:cross-platform-parity-discipline.

## 27. Words

| Where | Now | Write |
| --- | --- | --- |
| Quick Play hero, all | "Tap to play — customize anytime", "Click to play …", "Press OK …", "Jump straight into a round" | nothing: the card has a play symbol and says what it plays |
| Pass & Play, iPhone, iPad, Android (`PartyContainerView.swift:165`, `Party.kt:96`, `AppRoot.kt:1244`) | "Everyone shares one phone. Same questions, fair and square." | "Same questions for everyone." |
| Live join (`LiveJoinView`) | "Hosting? Drive the night from this phone" | "Host remote" |
| Host remote | "… the PIN from your laptop." and "The PIN is on the host screen, not the projector — …" | one line: "The code and PIN are on the host's screen." |
| Profile | "Tap your avatar to shuffle its color" | a shuffle symbol on the avatar, named "Change color"; a pencil beside the name |
| Club hub | "You're a member. Everything below is yours." | "Member" |
| Appearance | "System follows your device …" | nothing |
| Streak card | "🔥 12-day streak — play today's 7 to keep it going" | "12-day streak" |
| Web multiplayer tile | "Play vs CPU now" | "Real players, or the CPU" |
| Web Home | "Same trivia, native on every screen — play online here anytime." | nothing |
| Results | "Spoiler-free — safe to share" | nothing |
| Terms page | names "Ranked Seasons" as a Club feature | the six extras |

No em dashes in UI text: use a period, comma, or colon. Spell Play versus the CPU one way: "Play the CPU".
Policy pages (`privacy.html`, `terms.html`, `refunds.html`, `support.html`) use the site's type.

**Check.** The scan fails on an em dash in a UI string and on each phrase in the "Now" column.
**Skills.** app-method:mobile-first-density-design.

## 28. Documents

- WEB, ANDROID, and WINDOWS design documents: R-CLUB-1. All six: Trivia Night is mint; "chosen is blue";
  the Submit button; R-JOIN-1's camera line.
- WINDOWS-DESIGN 3.1: Esc does not quit. 4.1: rows open. 5.5: the Windows decision above, dated.
- `docs/ADVERSARIAL-DESIGN-LEDGER.md` W13: add what was left and that this closes it.
- `docs/CLUB-MARKETING.md` 35, 53, 104, and 112, and `terms.html:39`: Ranked Seasons is free and is not a
  Club extra. List the six.
- `PARITY.md`: the Mac column.
- `DECISIONS.md`: one entry, "One primary per Home, on every platform".

## For the question bank, not the screens

"In which country did the University of Texas tower shooting take place?" gives its own answer and makes a
quiz of a mass shooting; it was the first question on iPad and Apple TV. "Japan (founded 660 BC)" gives a
legend as a date. Both belong to `tools/corpus/quality_gate.py`: a rule that refuses a prompt whose subject
names its answer's country or state, and one that refuses shootings, bombings, and massacres as subjects.

---

# Sections for docs/SCREENS.md

Add these on top of #98. Each step's pull request commits the section for the screens it changes. The Owner
column stays empty: only the owner fills it. Also repair four lines `purpose.py` refuses today: Trivia
Night's `Views:` names `TVRoundIntroView`, which does not exist; `From:` in Multiplayer, Today's board, and
A game in play uses words that are on no button (`Play > Online Multiplayer`, `Play > DAILY TIDBIT > an
item`, `Play > QUICK PLAY`).

## Home

Files: TidbitsTrivia/iOS/Views/HomeView.swift, TidbitsTrivia/macOS/HomeView_macOS.swift, TidbitsTrivia/tvOS/ContentView_tvOS.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt, windows/Tidbits.App/Views/PlayView.axaml, windows/Tidbits.App/Views/PlayView.axaml.cs, windows/Tidbits.App/Views/DailyUi.cs, index.html, js/app.js
Views: HomeView, HomeView_macOS, ContentView_tvOS, HomeScreen, PlayView, page index.html
From: open
For: start a round of trivia

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Quick Play | anyone with two minutes | answer some trivia right away | most visits | |
| Daily Tidbit | someone who comes back each morning | keep their run of days going | most visits | |
| Join a game | someone at a table with a host | get in with everyone else | some visits | |
| Customize | someone who only likes history | be asked about that | some visits | |
| Trivia Night | someone with friends over | run an evening for the group | some visits | |
| Surprise me | someone who cannot decide | let the app pick | some visits | |
| Online Multiplayer | someone alone who wants a contest | take on somebody | some visits | |
| Pass & Play | two people and one device | take turns | some visits | |
| Previous Tidbits | someone back from a trip | do the days they missed | rarely | |
| Tidbits Club | someone who plays a lot | see what paying would add | rarely | |

## A game in play

Replace #98's section: add `windows/Tidbits.App/Views/GameView.axaml`, `GameView_macOS.swift`,
`GameView_tvOS.swift`, `AppRoot.kt`, `Versus.kt`, and `js/app.js` to Files, and GameContainerView_macOS,
DuelGameContainer, VersusContainerView, VersusScreen, VersusView, and PlayingScreen's caller to Views.

From: Play > QUICK PLAY
For: answer the question in front of them

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The question and its answers | anyone playing | pick the right one | most visits | |
| The story after an answer, with Next | the same | find out why and go on | most visits | |
| The score and the place in the set | the same | know how it is going | many visits | |
| The opponent's name and score | someone against a friend or the CPU | know if they are ahead | some visits | |
| Quit | someone whose bus came | stop now | rarely | |

## Running a Live night

Files: windows/Tidbits.App/Views/LiveCockpitView.axaml, windows/Tidbits.App/Views/LiveCockpitView.axaml.cs, TidbitsTrivia/macOS/MacLiveHost_macOS.swift, TidbitsTrivia/iOS/Views/NightHostView.swift
Views: LiveCockpitView, LiveHostView_macOS, NightHostView
From: Tidbits Live > an item
For: read out the question and move the room along

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The question and its answer | the host at the microphone | read it aloud | most visits | |
| Reveal, then Next | the same | show the room who was right and go on | most visits | |
| The teams and their points | the same | say who is ahead | many visits | |
| Lock | the same | stop late answers | many visits | |
| A team's − and + | the same, after an argument | settle it | some visits | |
| The code | the same, when someone walks in late | get them playing | some visits | |
| Clock controls | the same, with a slow table | give them longer | some visits | |
| The rest, in the menu | the same | print, fix a name, or end the evening | rarely | |

## Quick Match

Files: TidbitsTrivia/iOS/Views/QuickMatchView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/OnlineMatch.kt, windows/Tidbits.App/Views/QuickMatchView.axaml, js/app.js
Views: QuickMatchContainer, TVQuickMatchContainer, QuickMatchView
From: Play > Online Multiplayer > Quick Match
For: play against a stranger now

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The search for a player | someone who wants a contest | be put against somebody | most visits | |
| Sign in, or Try again | the same, when it does not work | get it working | some visits | |
| Play the CPU | the same, tired of waiting | have a game anyway | some visits | |

## Pass & Play

Files: TidbitsTrivia/iOS/Views/PartyContainerView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/Party.kt, windows/Tidbits.App/Views/PartyView.axaml
Views: PartyContainerView, PartyView
From: Play > Pass & Play
For: set up turns on one device

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Start Game | two people on a sofa | begin | most visits | |
| How many, and their names | the same | have the right people in | most visits | |
| Questions each | the same, short of time | make it quick | some visits | |
| Category | the same | pick something both know | some visits | |

## Join a game

Files: TidbitsTrivia/iOS/Views/LiveJoinView.swift, TidbitsTrivia/tvOS/ContentView_tvOS.swift, windows/Tidbits.App/Views/JoinPlayerView.axaml, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/LiveRoom.kt, js/live.js
Views: LiveJoinView, MacLiveJoinView_macOS, TVJoinGameContainer, JoinPlayerView, NightJoinScreen, LiveRoomScreen
From: Play > JOIN A GAME
For: get into the room the host opened

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The code and a name, with Join | someone at the table | be in before it starts | most visits | |
| Scan | the same, near the big screen | not type anything | many visits | |
| Host remote | the person running it | move the night along from their seat | rarely | |

## A story you have seen

Files: TidbitsTrivia/iOS/Views/StoryArchiveView.swift, TidbitsTrivia/macOS/StoryArchiveView_macOS.swift, TidbitsTrivia/tvOS/StoryArchiveView_tvOS.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/AppRoot.kt, windows/Tidbits.App/Views/StoryArchiveUi.cs
Views: StoryDetailSheet, StoryDetailSheet_macOS, StoryDetailView_tvOS
From: Tidbits Club > Story Archive > an item
For: read the fact again

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The question, its answer, and the story | someone who half remembers it | get it straight | most visits | |
| Ask me again | the same | see if it stuck | some visits | |
| Read on Wikipedia | the same, hooked | learn more about it | some visits | |
| Share | the same | show a friend | rarely | |

Move `StoryDetailSheet` out of Records' `Views:` line; it is not reached from there (5.2c).

## First run

Files: TidbitsTrivia/iOS/Views/OnboardingView.swift, android/app/src/main/java/com/learningischange/tidbitstrivia/ui/Onboarding.kt, js/app.js
Views: OnboardingView, OnboardingSheet_macOS, OnboardingScreen, dialog maybeShowOnboarding in app.js
From: open
For: find out what this is, once

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Next, then the last page's button | someone who just installed it | get to the game | most visits | |
| Skip | the same, in a hurry | get there now | many visits | |

Additions to sections #98 has: **Customize a game** gains the iOS, Mac, Windows, and web files and views.
**A shared question** gains `SharedItemView.swift` and its Mac twin. **Records** gains the Mac, TV, Windows,
and web files, and "Sign in" (someone with a new phone, came to have their scores there too, rarely).
**Leaderboard** keeps "Duel, beside a friend" on the Mac after step 21. **Settings** gains rows for the
name, "Review questions" (someone who keeps missing the same ones, came to see them more, some visits), and
"Relaxed timer" (someone who needs longer to read, came to not be rushed, some visits); its first row is
not "rarely".

# When it is done

`python3 tools/preflight.py`, then retake every screen a step names, then `grid.py` for what is still open.
On January 1, 2027, none of its 533 pairs of a screen and a device had passed, because each needs its
section above and a newcomers' reading.
