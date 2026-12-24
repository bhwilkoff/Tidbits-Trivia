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
- [x] Release notes drafted, including #52: `docs/release-notes/1.10.1.md`
- [x] #52 merged (#41, #45, #46, #47 in one); main green
- [x] Owner (2026-12-24): the challenge, activity, and weekly board wait for a
      later version. 1.10.1 submits the 2 boards and 9 achievements only
- [x] Main with #52 on real devices, screens looked at (2026-12-24 afternoon):
      iPad 6/6, iPhone 12 6/6, Apple TV 5/5 (a full Daily and Classic round),
      Pixel 8a 6/6, Android TV 5/5, Windows 8 scenarios, Mac 4 tabs, web 6
      routes at 375 px. #57 changed no app code
- [x] New in #52, seen on devices: the quit question (Pixel, Apple TV; only
      once there is an answer to lose), the close-the-night question (Apple TV),
      a half-played Daily resuming (Pixel), a friend match code (Pixel to
      Android TV, same first question on both)
- [x] Full round on iPad and iPhone 12
- [ ] Offline play then sync (#30): not tested; the harness cannot switch a
      device's network
- [ ] #42 (Windows "see how the world did") is open; not in 1.10.1 unless merged
- [x] Apple TV and Mac 1.10.1 versions have Game Center switched on
- [x] Shipped 2026-12-24 (owner's "ship"): App Store iPhone/iPad (12 items),
      Apple TV, Mac all waiting for review; Play production 1.10.1 (131);
      Microsoft Store submitted
- [ ] Watch the reviews until all five are live
- [ ] Later version: test challenge "Play" (needs a person at Xcode), move the
      weekly reset to Monday, then `tools/gc_submit.py`
- [ ] `tools/web_run.py`: use `agentweb.py` with a real 375 px viewport
- [ ] `tools/mac_run.py` raises the app over the owner's windows; move it to
      `macjob.py` and `macwin`
- [ ] Windows "club" scenario passes on the Home screen; make it check the
      Club door
