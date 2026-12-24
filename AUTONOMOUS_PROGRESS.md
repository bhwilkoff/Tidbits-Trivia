# Duo readiness loop (started 2026-12-12)

Owner: "make sure that we have updated it for both our most modern ways of
building, code checks/processes, and especially for iPhone Duo Support ...
create an autonomous loop to make sure you have fully researched,
implemented, and tested the updates before we push to the stores."

## Steps
1. [done] Research sibling apps (Duo) and template (process gaps)
2. [done] Warnings on iOS/tvOS/macOS (GKChallenge listener left on purpose)
3. [done] CI on xcode-27, skills synced, Play package default, Messages privacy manifest
4. [done] Duo design rules (iOS-DESIGN §13) and layouts, 1.10.0 (169), c5622a19
5. [done] Review, three Apple slices build; CI checked
6. [done] iPad Pro 12.9: Home, Records, question, reveal, picture, match, results in two
   columns. iPhone 12: Home, join, question, reveal, picture unchanged, no crash.
   Not reached: fold/strip/closed Duo, typed answers, live room, night host.
7. [ ] Cloud store build (needs the owner's yes: it uploads to App Store Connect)
6b. [done] Live nights (iPad host, iPhone host) and every mode and sheet on iPad and
    iPhone; Link Wall and walkthrough fixes. Large text: the app has no Dynamic Type.
8. [ ] Duo test tonight: install with devicectl, walk the §13 script, plus the Game
   Center dashboard button and an iMessage send (both code paths changed)
9. [ ] Submit to stores (after the owner's Duo test)

## Later, not in this release
- Play foldable screenshots and large-screen tier: April 2027
- Duo App Store screenshots (Asset Library API): April 2027
- Android targetSdk 37: August 2027

## Modernization (started 2026-12-12)

Owner: "we really need to support dynamic text and other more modern versions
of the design across platforms ... solve for all of that and your recommended
approaches". One platform at a time; nothing to any store.

- [done] Session hook, stale CLAUDE.md lines
- [done] Apple: Dynamic Type, reflow, VoiceOver labels, hit targets (iOS-DESIGN
      §14, Decision 063). Unseen at large sizes: live join/remote/host, iMessage;
      no VoiceOver walkthrough.
- [done] Dark mode design pass; owner approved A: "Die cut looks great. Let's do it!"
- [done] Dark mode, Apple (iOS, iPadOS, macOS, tvOS). Fixed on review: a crash
      from main-actor color closures, a truncated walkthrough title. Unseen: Mac,
      iMessage, any Duo.
- [done] Web: dark mode, rem type, wide layout, Relaxed timer (live, c74f52cb)
- [done] Android: dark mode, large-screen adaptive layouts, font scale (141 fixed heights)
- [done] Windows: dark mode, honor Text size, resize behavior
- [ ] Verify each on real hardware / CI, then report owner decisions

## Everything found (2026-12-12)

Owner: "And yes to fixing everything you found". Each goes in with its
platform's pass; the rest after the four passes.

- [done] Timed rounds at accessibility text sizes (and VoiceOver): longer clock or
      pause, so answers below the fold are not a race. All platforms; write the
      rule in the design docs and log the decision.
- [ ] Link Wall tiles and Expedition titles truncating: check web, Android,
      Windows, Mac
- [done] Ordering rows: per-row accessibility actions (Apple)
- [done] Live join, night host and lobby in dark and large text on iPad and iPhone
      (the phone remote screen is still unseen)
- [ ] VoiceOver walkthrough; Bold Text, Increase Contrast, Large Content Viewer
      on the capped HUD
- [ ] iMessage extension seen on screen (dark, large text, the new send path)
- [owner] Game Center: adopt the new challenge definitions or drop challenges; dashboard button on a device; replace the legacy GKChallenge
      listener (the last compiler warning)
- [ ] Harness: web host gets past the first-visit walkthrough; a run hosted on
      the Mac (waits on the owner's LuLu answer)
- [ ] Android: targetSdk 37 and toolchain, lint in CI (due August 2027)
- [ ] Store assets: Duo screenshots and Play foldable screenshots (due April
      2027; Duo ones can be captured on the owner's device)
- [ ] CI: workflow health check; web JS tests

Owner questions open: does the Relaxed timer apply to the Daily? Mac checks now
or later (LuLu allowed)?

Found in the Android pass: picture rounds were blank on Android (and Windows)
because Wikimedia 403s an unnamed request. Fixed. Android left: Live joiner
two columns, foldable hinge split.

Also done: Android live joiner two columns; Android night host served multiple
choice for shaped rounds in a fresh process (fixed, with tests).

## Duo test (2026-12-16, owner: "You can use the Duo for testing the newly optimized app")

Open inner display, landscape, iOS 27.1 SDK build 1.10.0 (169): all 29 screens in
dark and light, 8 at large text, a full game and results, the Duo hosting a night
(iPhone joining) and joining one (iPad hosting). 58+ launches, no crash reports
on the Duo, iPad or iPhone. Two columns and the side strip behave as designed.

NOT tested (cannot be set remotely): closed outer display, portrait, partly folded,
tabletop, folding mid-game, the fold-aligned column split. See memory
duo-device-testing for the options.

## 1.10.1 (170) readiness loop (started 2026-12-24; stops at the owner's "ship")

- [x] Release tool reuses the iOS draft that holds the Game Center items
      (read in `asc_release.py submit()`); draft still has 11 items
- [x] Server side current: database rules match the repository; Worker deployed
      2026-12-23 9:04 PM
- [x] Main green: Apple, Android, web, secrets (cf7665bc); Windows on its PR
- [x] Release notes drafted: `docs/release-notes/1.10.1.md`
- [ ] Another session's pull requests #41, #42, #44-#47 merged or left out
      (theirs to merge; do not push to them)
- [x] Owner (2026-12-24): the challenge, activity, and weekly board wait for a
      later version. 1.10.1 submits the 2 boards and 9 achievements only
- [ ] Later version: test "Play" (needs a person at Xcode: File > New > GameKit
      bundle, then Debug > GameKit > Manage Game Progress), move the weekly
      reset to Monday, then `tools/gc_submit.py`
- [ ] Main on real devices after those merges: iPad, iPhone 12, Apple TV, Mac,
      Pixel, Android TV, Windows box, web
- [ ] Apple TV and Mac versions have Game Center switched on (check once the
      1.10.1 versions exist)
- [x] Current main (bef1d159) smoke set on iPad and iPhone 12: 12 of 12, screens
      looked at (2026-12-24, 8:14 AM). Paywall still says Ranked Seasons until #46
- [ ] iPad/iPhone: play a full round, and offline play then sync (#30)

- [x] Current main on the Pixel 8a: smoke 6 of 6, screens looked at (2026-12-24)
- [x] Web: live routes pass. The three "clipped text" flags are false: at a true
      375 px (served locally) nothing overflows
- [ ] `tools/web_run.py`: use the agents' browser (`agentweb.py`) with a real
      375 px viewport; it now launches the owner's Chrome, which cannot lay out
      below 500 px
- [ ] Owner: `agentweb.py allow-network` so the agents' browser can reach the
      live site
- [x] Current main on Android TV (smoke 5 of 5) and the Windows box (8 of 8
      scenarios, fresh publish); screens looked at, apps closed (2026-12-24).
      Windows needs `TIDBITS_WIN_HOST` set and takes its own lease
- [ ] Current main on Apple TV and the Mac
