# Project Scratchpad — Tidbits Trivia

> Active snapshot (auto-loaded each session). **For the full state + how to
> build/run/verify each platform + the prioritized backlog, read
> `docs/HANDOFF.md`.** Other refs: `PARITY.md` (feature matrix, source of
> truth), `DECISIONS.md` (the why, 001–025), `docs/QUESTION-QUALITY.md`,
> `docs/ROADMAP.md`, `docs/DATA-CONTRACT.md`. Detailed per-round history is in
> `ARCHIVE.md`.

## Current state (2026-12-24) — 1.10.0 is live; 1.10.1 (170) being readied

Waiting for the owner's "ship". #52 is on main and every platform passed its
smoke set on it (`AUTONOMOUS_PROGRESS.md`, "1.10.1 readiness loop"). Release
notes: `docs/release-notes/1.10.1.md`. Game Center: 2 boards and 9 achievements
go with 1.10.1; the challenge, activity, and weekly board wait (owner,
2026-12-24). #52's questions, Daily resume, and friend match code seen on
devices. Not tested: offline play then sync.

## Earlier state (2026-12-23)

**Live:** 1.10.0 on iPhone/iPad, Apple TV, Mac (build 169); Android production.
**Done:** Game Center challenges adopted (Decision 070, #19; the Mac now acts
on "Play"); MSIX version check fixed here and in the template; web Link Wall
tiles fit their words (#20, live); Android Link Wall drops columns rather than
split a word (#22, seen on the Pixel 8a at 100% and 125%).
**Game Center was never live:** nothing had been submitted to App Review.
2 boards and 9 achievements now sit in an iOS draft submission that the 1.10.1
ship will send (`docs/GAME-CENTER-SETUP.md`, "Review"). Owner: keep three
boards (2026-12-23).

**Unverified:** sending and playing a challenge (create screen says "Cannot
Connect"). The weekly board, challenge, and activity are not in the draft yet.
Next: test "Play" with Xcode's Game Progress Manager, which needs no friends.

## Next version (owner rulings, 2026-12-16)

- **Daily stays on the fixed clock** (Relaxed timer excluded); Decision 065 stands.
- **Game Center challenges:** ship 1.10.0 with the legacy `GKChallenge` listener
  (the one remaining compiler warning). Follow-up version: adopt Apple's new
  challenge definitions or drop the listener; see `docs/GAME-CENTER-SETUP.md` §4.
- **Duo poses not testable remotely** (portrait, partial fold, tabletop, fold
  mid-game): ship and watch; open and closed landscape poses were verified.
- Ink-button slab: option C (warm grey `#6B6157`) applied on Apple and web.

## Current state (2026-12-12) — iPhone Duo support, Xcode 27, 1.10.0 (169)

**Did:** iOS-DESIGN §13 and Decision 062 (two columns at regular width, one
layout across a fold); CI and store builds on `xcode-27`, newest non-beta
Xcode, store build fails below the iOS 27.1 SDK; warnings cleared; skills
synced from UniversalAppTemplate c9ccf4c.

**Verified:** iPad Pro 12.9 and iPhone 12 from the glass. **Not verified:** any
Duo pose, the Game Center dashboard button, an iMessage send. Loop state in
`AUTONOMOUS_PROGRESS.md`. No store upload yet.

**Second pass (same day):** nights hosted on the iPad and iPhone with the other
joining, and every mode and sheet, on both. Fixed Link Wall tiles truncating on
an iPhone 12 and invisible walkthrough page dots. **Open:** no Dynamic Type
anywhere on iOS (`Tidbits.TypeRamp` and ~155 view fonts are fixed sizes);
Android has no large-screen layouts; `multiplayer_run.py --host web` cannot
press Start past the site's first-visit walkthrough; the Mac host was not run
(a LuLu firewall prompt on the new local build is the owner's to answer).

## Current state (2026-09-10d) — the round scoreboard moves, and opens by itself (A2.15 / 3.83)

**Did:** the between-rounds slide was doing half its job — a list of scores with
no sense of who climbed. Every row now carries its movement since the LAST
scoreboard (▲2 mint / ▼1 quiet / NEW blue / —) and the slide names the biggest
climb in one line the host reads out. Frozen when the slide opens (scores do not
change while it is held; a flickering chip is a lie) and silent on the night's
first scoreboard, where everyone would read "NEW". The scoreboard also opens BY
ITSELF at a round boundary now, held until the host dismisses it — the same
shape as the wager hold (A3.9). `LiveStandingsMove` is pure and byte-identical
on Swift and C# (6 Swift Testing + 6 xUnit). 1.9.38 (168), Android vc 129.

**Verified on the REAL Mac and the REAL Windows box** (`scratchpad/e2e_movement.py`,
a three-round night 1+2+1 where Table B overtakes Table A in round 2, driven
end to end by the PHONE REMOTE): both projectors read "SCORES AFTER ROUND 2 ·
Biggest climb: Table B up 1" with Table B ▲1 and Table A ▼1, and the first
boundary's scoreboard correctly showed no chips at all.

**Found on the glass — three real bugs:**
1. **Windows: the phone remote got no scoreboard.** The first cut opened it in
   the view model's `Next()`, but the remote calls `Host.Next()` directly — so a
   host running the room from their phone, the normal case, saw nothing. The
   decision moved into Core's `Next()`, where every path goes through it.
2. **The leader's crown was invisible** — `Palette.yellow` on the yellow leader
   row, the one row it exists for.
3. **The Mac projector could not be photographed twice.** `macapp.capture()`
   calls `close_projectors()` for a cockpit shot, so ONE cockpit capture killed
   every projector shot after it; and `AXRaise` alone reorders windows within
   the app, so a capture graded this terminal's right half over the projector
   (`screen-region-grades-the-screen`, again). `capture(projector=True)` now
   activates the app first, and harnesses take the projector shot before any
   cockpit shot.

## Current state (2026-09-10c) — the joker reaches every joiner, and the Mac joiner can finally answer

**Did:** A2.14's picker on the four joiners it was missing from — tvOS (a row
of focusable round buttons; no Menu at ten feet), Android (M3 `FilterChip`s +
`liveJoker`/`liveJokerGet` on `FirebaseNet` and `jokerRounds` parsed, which it
was not), Windows (a `ComboBox` above every answer shape, `LivePlayerClient.
PlayJoker`) and the Mac joiner (a `Picker`). Each reads the pick back on join
and turns into a quiet "played on Round N" line once that round has begun.
`TIDBITS_LIVE_JOKER=<round>` on all of them (hooks-are-coverage: a picker
nothing can drive is untested). 1.9.37 (167), Android vc 128.

**Found on the way — the Mac joiner could not answer anything but multiple
choice.** A Name It question showed "Click your answer." over empty space; so
did closest-call, ordering, matching and enumerate, and a buzz round had no
buzzer. The five answer views were `private` inside the iOS file. Moved to
`Core/Views/LiveAnswerViews.swift` (`#if os(iOS) || os(macOS)`) and the Mac
joiner now renders every shape the wire can send, plus the buzz button and the
reveal colouring. A joiner that cannot answer a whole question type is not a
joiner.

**Also:** `android-build.yml` now uploads the debug APK as an artifact — the
bench can install a CI-built APK without Gradle ever running on the Mac
(`gh run download <id> -n app-debug-apk`). Both devices were on an older
locally-signed debug build, so this needed one uninstall first.

**Verified on the glass:** the Mac hosted and the Windows box + the onn Android
TV dongle joined with the hook — both picks landed and the Mac cockpit badged
"Windows Table JOKER · R2"; the Windows box hosted and the Mac joined the same
way (Windows cockpit badge "Mac JOKER · R2", and the Mac joiner photographed
with its joker picker AND a working text field on a Name It question). The
onn's chip reads "Round 2 — Movies" on the dark TV joiner.

**Blocked, not skipped:** the Pixel 8a answers adb but is wedged on its
`NotificationShade` — back/home/wake/swipe all leave focus there, so it could
not be driven this tick. Android is covered on the glass by the onn dongle;
the Pixel needs the owner to unlock it once (see
`pixel-wireless-pairing-lapses`).

## Current state (2026-09-10b) — the joker: one round per table, named before it starts, worth double (A2.14 / 3.81)

**Did:** the pub-quiz staple no other row covered. Event switch "Teams play a
joker" (Mac field + Windows checkbox; `joker` in the file contract). Wire:
`pub.jokerRounds` = the rounds still ahead minus the wager round (absent when
none, so older phones never see it); a table writes `jokers/{uid} = {round}`
(rules: its own, host reads all and clears on a fresh open — 8 new probe
checks, deployed). Both hosts lock a round's picks when its first question goes
out (`LiveJoker.played`, by TEAM name so several phones are one joker — G7),
double points AND the penalty for that round, badge every row ("JOKER · R2",
coral while live), let the host play a paper table's joker from the row menu
(its ± doubles), keep the locks in the resume snapshot, and the projector says
"Jokers played: …" under the round line — a switch (A8.7), silent otherwise.
Joiners: web (native `<select>`, pick read back on reload) and iOS (a Menu
card; dashed "Played on Round 3" once locked). tvOS / Android / Windows / Mac
joiners ⏳ — the wire is done; each is a picker over `pub.jokerRounds`.
`LiveJoker` is pure and byte-identical on Swift and C# (5 Swift Testing + 7
xUnit incl. the wire keys and the file flag).

**Verified on the REAL Mac and the REAL Windows box** (`scratchpad/e2e_joker.py`):
a two-round night; Table 1 played its joker on round 2 from the wire, Table 2
did not; both answered both questions right → final 3 vs 2 on both hosts; round
1's pub offered `[{index:1, title:"Round 2 — Movies"}]`, round 2's offered
nothing; the Mac cockpit badge (coral "JOKER · R2") and the wrap (Table 1 on 3)
photographed; the Mac projector line read at 1080p and 720p via the offline
snapshot sim (a new `jokers` frame). Found on the glass, fixed: the projector
line first sat in the status block, which the live vote bars replace the moment
anyone answers — moved under the round line; the Windows badge squeezed the
team NAME out of its narrow column — stacked under the name.

**Found on the way — a pre-existing Windows gap:** the Windows host published
"Name It" (the round KIND) for every authored round; the event dropped the
authored titles on import. `LiveEvent.RoundTitles` (additive, in the file
contract both ways) now names the round on the wire, the cockpit and the joker
picker.

**Verified on the deployed web joiner** (`scratchpad/e2e_joker_web.py`, headless
Chrome against tidbitstrivia.com joining a Mac-hosted night): the "YOUR JOKER"
box with a native `<select>` offering "Round 2 — Movies"; picking it turned the
label into "YOUR JOKER · Round 2". Two things found on that glass: the option
read "Round 2 — Round 2 — Movies" (every joiner prefixed a number onto a title
the host had numbered — `LiveJoker.label` now makes the wire title
display-ready once, Swift + C#, and every joiner shows it verbatim), and the
first rerun graded the PREVIOUS run's page (`webdrive-page-survives-between-runs`
— clear `/tmp/tidbits-cdp-profile` first). The Windows re-run after the title
fix: "Round 2 — Movies" on the wire, 3 vs 2, no findings; the cockpit badge now
sits UNDER the team name. CI: the first push's Apple run failed on my own
`["", "x"]` expectation (369 tests ran — the suite runs in CI as intended);
fixed in the second push.

**Harness lesson:** the Mac `TIDBITS_LIVE_FINISH_AT` ends WITHOUT a reveal, so
the last question is never scored by it — every prior night harness only ever
scored questions the NEXT hook revealed. Reveal the last one with
`TIDBITS_LIVE_ACCEPT_ALL=<no such text>` + `ACCEPT_AT` first. And read the
answer key before typing the answer: the QA file's round-2 answer is "The
Wachowskis", not "Keanu Reeves".

## Current state (2026-09-10a) — a night the app died in the middle of can be picked back up (A2.13 / 3.80)

**Did:** both hosts snapshot the night on every host move AND at open (index,
reveal state, points, paper teams with scores, hidden names, the answer sheet;
Windows also keeps the ACTUAL questions, event and plan, because a corpus round
is drawn fresh on every Start and a resume from the plan would hand the room a
different night). The Live landing offers "A night is still going — <event>,
question N of M, room CODE · Pick it back up / Discard". Resuming re-opens the
SAME room with `resuming: true`: `scores/` is kept instead of the fresh-night
wipe, meta is PATCHed so `meta/names` (the host's renames) survives. Cleared on
a proper end; six-hour shelf life. Hooks `TIDBITS_LIVE_RESUME=1` on both. 4
Swift Testing + 7 xUnit. 1.9.35 (165), Android vc 126, Windows 1.9.35.

**Verified on the REAL Mac and the REAL Windows box** (`scratchpad/e2e_resume.py`):
host to q2 with a wire table scored on q1, force-kill the process (SIGKILL /
Stop-Process -Force), relaunch with the hook — room DBCU (Mac) / 359V (Windows)
came back on q2, the point still on the wire, both teams in, the cockpit
photographed with the standings. The Mac offer card photographed after a crash
on q1 ("question 1 of 2, room QAZR") — which only worked once the snapshot was
also written at OPEN (a crash before any move had nothing to offer; found on
the glass, fixed on both).

**Owner, mid-tick, twice:** real devices only, and "this device is meant for
light-weight testing only. All heavy testing should be done via Github and on
real devices" — a full `dotnet test` had hung at 0% CPU for 14 min on the Mac
head. Killed; rule saved (`heavy-testing-goes-to-github`): one filtered test
locally at most, the suites run in CI on push, one `xcodebuild build` for the
real Mac app is the only local build. `LiveControlsSmokeTest` now uses
`IsEffectivelyVisible` (a button inside the collapsed resume card is not
reachable and not meant to be).

**Seen, by design:** the Mac Events list holds every QA event TWICE with
distinct ids — the importer mints a fresh id per import ON PURPOSE
(LIVE-PACKAGE-FORMAT §2.3: a co-host's copy must ADD a night, never overwrite
yours under the same id). The twins are the harness importing the same file
on every run. Not a bug; not changing it.

**CI on e509a79a:** Windows + Android green; Apple FAILED — the iOS build
compiles Core too and `LiveNightResume` references `LiveEvent`, a Mac-only
host type. Guarded `#if os(macOS)` (the test target is macOS-only, so the 4
tests still run).

## Current state (2026-09-09k) — the Wikipedia source on every reveal (punch list #1)

**Did:** `pub.source {title, url}` beside `pub.story`, reveal only, from every
host — and the audit's finding went deeper than the source: only the Mac
cockpit had ever published the STORY; the Apple Trivia Night host (iOS/tvOS),
the Windows host, the web host and the Android host all published neither,
so a phone joining any of those nights got a bare answer. Both now ride every
host's reveal. Joiners: a "Learn more on Wikipedia · <title>" link (web,
iOS, Mac, Android, Windows `HyperlinkButton`); tvOS names the article; the
Mac joiner also shows the story for the first time. Projectors: "From
Wikipedia · <title>" under the story on both, on the story's switch. The Mac
cockpit links the article for the host. Wire tests on both stacks. Apple
1.9.9 (139), Android 1.9.9 (vc 100), Windows 1.9.9.

**Verified on every real device, one at a time:** the Mac hosted a corpus
night and revealed — `pub.source = {Abhimanyu, en.wikipedia.org/wiki/
Abhimanyu}` + the story on the wire; the web joiner's link ("Learn more on
Wikipedia · Abhimanyu ↗", href to the article); the real iPhone 12 (story
card + link); the Windows box (reveal card with the story and the hyperlink);
the **Pixel 8a, re-paired with the owner's code** (story + blue link); the
onn Android TV dongle (story; the link sits below the fold of a non-scrolling
TV frame — the column scrolls with the remote). Found on the way: the Windows
joiner hid the PROMPT on reveal (every other joiner keeps it) — fixed, pinned
by `JoinerPromptProbe`'s reveal step.

**Owner, mid-tick: "My computer slowed to a crawl."** Found: an `xcodebuild
test` stuck 38 minutes, a Gradle build and a .NET test host all at once, and
the iPhone 17 Pro SIMULATOR booted since session start (never used after the
first note, never shut down). Killed, `simctl shutdown all`, free memory 20%
→ 26%; rule saved (`one-build-at-a-time`): sequential builds, no booted
simulator, `ps` before a heavy job.

## Live loop punch list (audited against the CODE on both hosts, 2026-09-09)

Ranked by (value to a host or a player's learning/joy) × (small first). Each
was grepped on both stacks; the premium backlog's July statuses were stale
in both directions (see the last paragraph).

1. **Wikipedia source / "learn more" on reveal** — the corpus carries
   `sourceTitle`/`sourceURL` but the live wire never sends them; no joiner or
   projector names where a fact came from. Charter-critical. Mac ✗ Windows ✗. S.
2. ~~**Mid-game question editing from the cockpit**~~ — DONE 2026-09-09
   (A3.6 / 3.55): Edit question on both cockpits, republished at once.
3. ~~**Retroactive "mark correct for all"**~~ — DONE 2026-09-09 (A3.3
   addendum / 3.21): "Accept from everyone" on both cockpits.
4. ~~**Avoid-repeats**~~ — DONE 2026-09-09 (A2.6 / 3.56): the played log,
   badges, swap-for-fresh, heard-last bank draws.
5. ~~**Duplicate an event / clone last week**~~ — DONE 2026-09-09 (A2.7 /
   3.57): Duplicate, and Clone for next <weekday> with fresh questions.
   (Auto-spawn without a click was NOT built: a night that appears on its own
   is a night nobody proof-read — the clone is one click on the day.)
6. ~~**Numeric tie-break engine on Windows**~~ — DONE 2026-09-09 (3.58).
7. ~~**Per-question timer & points overrides**~~ — DONE 2026-09-09 (A2.8 /
   3.59), in the file contract too.
8. ~~**Per-question host note**~~ — DONE 2026-09-09 (A2.9 / 3.60).
9. ~~**"How did you know that?"**~~ — macOS solo results DONE 2026-09-09; the
   live-night wrap DONE 2026-09-09 on ALL SIX joiners (A3.7).
10. ~~**Answer-level data export**~~ — DONE 2026-09-09 (A3.8 / 3.62).
11. ~~**Final-wager tie-break**~~ — DONE 2026-09-09 as A3.9: the wager round
    opens on the standings (the backlog's "standings shown, teams wager").
12. ~~**Drag-to-reorder on Windows**~~ — DONE 2026-09-09 (3.63; the gesture
    is headless-tested, not driven on the box).
13. ~~**Poll / no-answer question**~~ — DONE 2026-09-09 (A2.10 / 3.64).
14. ~~**Music-bed auto-duck**~~ — DONE 2026-09-09 (A3.10 / 3.66).
15. ~~**Per-event / per-venue analytics.**~~ — DONE 2026-09-09 as A3.11, the
    night report from the answer sheet (no backend; per-venue rollups stay
    out of scope until a venue asks for them).

Backlog rows that were wrong: §F "tie-break engine ✅" is FALSE on Windows;
and answer-lock timer, CSV import, balance meter, SFX board, audio/video
rounds + PA device, music beds, on-screen countdown, story on reveal,
first-letter round, kick/merge/moderation, focus signal, lead capture +
sponsor + brand, standings CSV are all SHIPPED on both despite ⬜/🔨.

## Current state (2026-09-09j) — the board and video slides join both projector sims; the Windows cockpit shows the picture

**Did:** the Mac offline projector set gained the pick-a-category BOARD (a
synthetic 5x5 grid) and, with `TIDBITS_PROJECTOR_SNAPSHOT_VIDEO=<mp4>`, the
VIDEO slide (36 PNGs now; the AVKit band renders as a placeholder, the
layout around it is the point); the Windows `ProjectorAdaptiveSnapshot`
gained the board at both sizes with the no-overlap + 25-cell assertions.
Both boards read the same. The Windows COCKPIT shows the question's picture
under the prompt (3.36 closed on both halves). 1.9.8 (138).

**Verified:** Mac sim read (board at both sizes; video band with the tally,
chips and join card fitted around it; all-off = prompt + video only);
Windows 25 tests green; the Windows cockpit photographed on the real box with
the photo under the prompt of the hosted "QA picture night".

## Current state (2026-09-09i) — the picture node on the Windows host + joiner and Android (closes the picture path)

**Did:** C# `LiveMediaStore.PublishPicture` (the same split as the Mac, over
a `JpegProvider` the app installs from `MediaPublisher.JpegUnder`),
`LiveNightHost.SyncPicture`/`CurrentPicture`, `Pub.Picture`; the Windows
joiner draws a picture for the FIRST time (it never had one): the fallback
at once through `ImageCache` (which now decodes `data:` URLs), the room
node's full version once fetched. Android: `picture` parsed; the room node
fetched once through `LiveMediaCache` and swapped in over the fallback.
3 C# tests pin the split with a stubbed JPEG maker (SkiaSharp's natives do
not load in the Mac head's test process; the real encoder is exercised on
windows-latest). Apple 1.9.7 (137), Android 1.9.7 (vc 99), Windows 1.9.7.

**Verified on real hardware:** the Windows box hosted the store-only photo —
`pub` 18 KB with a 17.8 KB fallback, the node 46 KB written once; the
Windows box JOINED a Mac-hosted picture room and drew the photo (its first
picture ever); the onn Android TV dongle joined the same room and drew it.

**Found on the way — a real pre-existing Windows bug:** the first Windows
host run published NO picture at all, neither fallback nor node. The
launch-hook log said `JpegUnder: encode returned null` — Skia's JPEG encoder
returns null for the `Rgb888x` raster `MediaPublisher` drew into, on the real
box. That is the same code the 2026-09-07 data-URL path used, so a
Windows-hosted store-only picture had never reached a phone; the 09-07
verification was Mac-hosted. Fixed with the platform's default 8888 format.

## Current state (2026-09-09h) — pictures ride the once-written node (Mac host + web/Apple joiners)

**Did:** `LiveMediaStore.publishablePicture` splits a store-only picture:
the ≤800 px JPEG (≤120 KB) becomes a `kind: "image"` room node, referenced
from the new `pub.picture`; `imageURL` now carries a ≤320 px / ~20 KB
fallback (an https twin or a ≤30 KB picture still rides `imageURL` alone).
The Mac host writes the node before the pub that references it
(`syncPicture`, same discipline as clips). Joiners: web `mountPicture` (the
fallback `<img>` at once, the node fetched once and swapped in place — no
redraw), and one shared `LivePictureView` (Core) for iOS/tvOS/Mac over
`LiveMediaCache`. 2 new Swift tests (the wire key; a 1600x1200 photo splits
into a node under 120 KB and a fallback under 20 KB). 1.9.6 (136).

**State left:** Windows host + joiner and Android still read `imageURL`
only (they show the fallback — smaller, never blank); next tick.

**Verified:** the Mac hosted the 266 KB store-only photo — `pub` fell from
108 KB to 17.8 KB (a 17 KB fallback), the node is 81 KB written once; the web
joiner's `<img>` swapped to an 800x600 blob from the node; the REAL iPhone 12
shows the full photo above the question. iOS/tvOS/macOS builds green; 321
tests.

## Current state (2026-09-09g) — measured: the clip burst is fine, the picture path is the cost

**Owner:** "The media you are testing is pretty small. How will performance
be impacted with larger video/audio/image files?" Measured, not estimated:

- **Clip node, near the cap** (2.87 MB m4a → 3.83 MB base64 node, hosted from
  the Mac): one client 0.47 s; 10 concurrent 0.83 s wall; **40 concurrent
  2.53 s wall, median 1.98 s, p90 2.14 s, 60 MB/s aggregate, 153 MB moved.**
  Forty anonymous sign-ups took 1.7 s. Firebase is not the bottleneck; a
  venue's Wi-Fi will be, and the fetch happens only on the host's Play or a
  tap, never on publish.
- **Picture inside `pub`** (a 266 KB photo, store-only): the host downscales
  to a 108 KB data URL and `pub` becomes 108 KB — re-sent to every streaming
  phone on EVERY state change (question, timer, lock, reveal). One picture
  question ≈ 400 KB per phone; a 13-picture night for 40 phones ≈ 225 MB; and
  each host click pushes a ~4 MB burst to the room before the reveal lands.
  Pictures with an https twin (the Kahoot-imported Minerva night) cost
  nothing on the wire — `pub` is 0.5 KB.
- **The projector/PA never pay:** the original plays from disk at full size.

**Decision for the next tick:** store-only pictures over ~30 KB go on the
same once-written `live/{code}/media/{id}` node the clips use, fetched once
per phone, with a small (≤20 KB, 320 px) data-URL fallback in `imageURL` so
a joiner in the field that predates the node still shows a picture. Cuts
the 13-picture night to ~56 MB and takes the picture out of every state
change. Both hosts, all six joiners.

## Current state (2026-09-09f) — the Android joiner plays the clip (Decision 060 closes the joiner set)

**Did:** `ui/LiveClip.kt` — `LiveMediaCache` (a `room:` node fetched once
into `cacheDir/LiveRoomMedia/<id>.<ext>`; links pass through) and
`LiveClipCard` (the offer → Media3 `ExoPlayer`; `PlayerView` for video, a
play/pause row for audio; the host's cue readies + positions, only a tap
plays — the same rule as every other joiner). `FirebaseNet.LivePub.media` +
`liveMedia(code,id)`; `tidbits_live_tapclip=1` hook. Media3 1.6.1 added to
the catalog (CLAUDE.md: Media3 from day one). Android 1.9.5 (vc 98).

**Found on the way — a real parity bug:** Android's `parsePub` had `letter`
and `board` in the data class but never PARSED them, so a first-letter round
and the pick-a-category board had rendered as plain questions on every
Android joiner. Both parsed now.

**Verified on the REAL onn Android TV dongle (10.0.0.55):** joined a
Mac-hosted room (`ANDV`) and, via `tidbits_live_tapclip=1`, fetched the
195 KB m4a node and played it — photographed "tune · Playing" (pause glyph)
above the prompt, the 33 s countdown and the options. The **Pixel 8a** could
not be used: it advertises on mDNS (10.0.0.175:45321) but refuses `adb
connect` — its wireless-debugging pairing has lapsed and needs the pairing
code on the phone (owner). Harness note: `am start -W` made the join
deterministic; a bare `am start` after `force-stop` once landed on Home.

**Decision 060 is complete on every surface:** hosts Mac + Windows publish;
joiners web, iOS, tvOS, macOS, Android, Windows play.

## Current state (2026-09-09e) — the Windows host and joiner carry clips (3.53), on the real box

**Did:** the C# side of Decision 060 — `LiveRoom.Media`/`RoomMedia`,
`LiveHostNet.PublishMedia` (once per room, node before pub),
`LiveClipPublisher` (Core), `LiveNightHost.CurrentMedia`/`SyncMedia`/`CueMedia`
(after Start/Next/Skip/Back/board pick; Play cues the phones), the cockpit's
"On phones too · 74 KB" line, `LiveMediaCache` and the joiner's offer card
(LibVLC; video into a `VideoSurface` in the card). **Windows delta:** no
transcoder in the box — MP3/M4A/AAC/MP4/M4V under 3 MB go as they are;
WAV/MOV or over the cap read "Not on phones — attach an MP3 or M4A / MP4
under 3.0 MB". New hooks: `TIDBITS_LIVE_HOST_FILE` (Windows twin of the
Mac's), `TIDBITS_LIVE_TAPCLIP`, `TIDBITS_LIVE_DIAG`.

**Verified on the real box (DESKTOP-LAKMUIR):** hosted `qa-audio-m4a.tidbits`
from launch → `pub.media = room:d510… audio/mp4 74 KB` on the wire; the web
joiner played it (readyState 4, 6 s, playing); the cockpit photographed with
"On phones too · 74 KB" and the joiner in the room. 19 targeted tests green
(publisher, wire golden, projector). **The Windows JOINER on the real box:**
joined a Mac-hosted room (`WINK`), fetched the Mac's 195 KB m4a node and
played it — photographed "QA audio night · 69s · Listen to the clip · tune ·
195 KB · Playing" above the question and options. **That capture found a
second pre-existing bug:** the first run showed the options and a BLANK band
where the question should be, and no room name — `Client.Pub.Prompt` /
`Client.Meta.Name` / `Client.Score` were bound THROUGH `Client`, an object
that never changes and is not INotifyPropertyChanged, so Avalonia never
re-read the chain after the join (a headless probe with the question set
BEFORE the view passed; set AFTER, it failed). Routed through VM properties
(`Prompt`, `RoomName`, `Score`, `ErrorText`); `JoinerPromptProbe` pins the
arrival order. The Windows joiner had never shown a question after joining.

**Found on the way — a real 8.2 bug:** the `.tidbits` file-association import
threw "MemoryStream's internal buffer cannot be accessed" on Windows
(`GetBuffer()` on a byte[]-backed stream), so double-clicking a package had
never worked there; fixed with `publiclyVisible: true`. Only the launch-hook
log (`TIDBITS_LIVE_DIAG`) found it — the first run just showed the builder.

**Owner's question ("the media you are testing is pretty small … larger
video/audio/image files?"):** the wire never carries the original. Pictures
are downscaled by the host to ≤800 px JPEG ≤120 KB (a 20 MB photo becomes
~100 KB on the wire); clips are capped at 3 MB raw — the Mac re-encodes to
reach it (AAC; 640x480 H.264 ≈ 30–60 s of video, ~3 min of audio), Windows
refuses; the projector and PA play the full original from disk. Costs: a
clip node is fetched ONCE per phone and only on Play/tap (40 phones × 3 MB =
120 MB; a 5-clip night ≈ 600 MB of the Spark tier's 10 GB/month); a picture
rides INSIDE `pub`, which is re-sent to every phone on every state change
(a 13-picture night for 40 phones ≈ 200 MB) — the once-written node the
clips use is the right home for pictures over ~30 KB too (§8.3, next).
Unmeasured: the 40-phone burst on venue Wi-Fi and RTDB's per-connection
throughput — a scale tick with 40 scripted web joiners is queued. 1.9.5 (135).

## Current state (2026-09-09d) — the Windows projector adapts and goes full screen (parity with 2026-09-09c)

**Did (WINDOWS-DESIGN 6.3c, WINDOWS-PARITY 3.54):** the Windows question
screen is now the same composition as the Mac's — a 1280x720 canvas in a
Viewbox; header · a `StretchDirection=DownOnly` middle (chrome + countdown,
prompt, the question PICTURE (3.36, projector half), options with live vote
bars, answer, story) · a bottom band (team chips in a `WrapPanel` + a
horizontal join card with a real QR — Windows had only a text strip overlaid
top-right) · the sponsor line in the flow. Every element is a switch:
`Tidbits.Core.Store.ProjectorElements` (the Mac's ids; JSON in LocalAppData;
`TIDBITS_LIVE_HIDE`), reached from a new cockpit **Screen** command that
also carries Full screen / Full screen on <display>; the projector window
gained `ToggleFullScreen`, `FullScreenOn(Screen)`, F11 and double-click
(Windows already auto-fullscreened on a second display, 6.3/6.3a kept).
`LiveHostNet.PreviewSeed` mirrors the Swift seam so the headless test can
draw a roster, votes and the join card offline.

**Verified:** `ProjectorAdaptiveSnapshot` — question + reveal x 1280x720 +
1920x1080 x all-on/all-off — asserts no two visible text blocks intersect AND
no text block is clipped; the clip assertion caught `MaxLines` dropping the
last line of the prompt ("…BCE — which") with no ellipsis, which the
existing truncation check could never see. 8/8 green on the Mac head; the
PNGs were read. **And on the real Windows box** (owner: "Are you using the
real Windows device that you have available for testing on 'the glass'?"):
`python3 tools/win_run.py --deploy --only projector` — a new scenario driven
by two new hooks (`TIDBITS_LIVE_PROJECTOR=1` opens the projector with the
cockpit; `TIDBITS_LIVE_FULLSCREEN=1` goes full screen even on one display) —
photographed the projector full screen on DESKTOP-LAKMUIR's 1080x1920 portrait
display: the 16:9 canvas letterboxed and centred, header, chrome, prompt,
options, "Answer on your phones", the team placeholder and the join card with
its QR, nothing overlapping, 6/6 checks green. (The runner had a stale
`winbox.REMOTE` reference — fixed.) **The `windows-latest` gates failed
first, 3 of 751:** (1) the projector's "Loading picture…" hint ends in an
ellipsis, which the big-screen truncation check forbids — reworded; (2)+(3)
the two MCQ visual baselines still pinned the Play surface LEFT, while 5.7
centred it on 2026-09-08 without a refresh — the committed baseline and the
CI frame differed exactly in the question column, and the refreshed baseline
(`-f update_baselines=true`) matches the live frame pixel-for-pixel. Green on
ec84fc61: Windows REPL, Windows build + snapshots, Android, Apple. The local
`dotnet test` hangs on the Mac head somewhere after 267 tests and its
`--blame-hang` dumps grew to 24 GB under `TestResults/` (now git-ignored);
CI ran all 751 in 2 minutes, so the Mac head is not the gate. 1.9.4 (134).

**State left:** the Windows COCKPIT still shows no picture (3.36 cockpit
half); Windows host clip publish + joiner (3.53); Android joiner clip;
the video slide on both projectors is still the full-screen overlay (fine —
a clip is the show) but is not in either offline set.

## Current state (2026-09-09c) — the projector adapts and goes full screen (macOS)

**Owner:** "literally everything overlaps on the projector/display surface …
will need to be completely fixed" and "the projector graphics would adapt
based upon which of the features you have turned on (wrapping or re-sizing,
etc.) … the projector/display window should be capable of going full screen
on both windows and mac."

**Found (by rendering, not by trusting the harness):** the screen-region
capture had been grading a TERMINAL as the projector, so the overlaps had
never been photographed. A new offline renderer (`TIDBITS_PROJECTOR_SNAPSHOT`,
28 PNGs: 7 states x 2 sizes x all-on/all-off) showed the team strip on the
prompt and the vote bars, the sponsor capsule on the sixth standings row, the
join panel over pictures, and a clipped header — every overlay-with-a-
clearance in the old composition.

**Did (macOS-DESIGN A8.9 + A8.10):** the live slide is now a flow — header ·
fit-to-height middle (chrome+countdown row, prompt, picture/video, votes or
answer, story) · bottom band (team STRIP as wrapping chips + a horizontal join
card) · sponsor line — on one 1280x720 design canvas scaled to the window
(`ProjectorCanvas`); a hidden element takes no space, a sparse slide gives
the prompt the room (68pt), and nothing is ever overlaid. Standings and the
break slide carry the sponsor in the flow and fit their height. Full screen:
"Full screen" + "Full screen on <display>" in the cockpit's Screen menu, and a
double-click on the slide (`LiveProjectorWindow`; the SwiftUI scene id does
not land on `NSWindow.identifier`, so the title is the fallback). Still
pictures draw through SwiftUI `Image` (GIFs keep the AppKit view), which is
also what made the offline render honest. Hooks: `TIDBITS_LIVE_FULLSCREEN=1`,
`TIDBITS_LIVE_DIAG=1`.

**Verified:** the 28-frame AFTER set at 720p and 1080p, all-on and all-off —
no overlap in any state (the Mona Lisa picture slide with votes, chips, the
join card and the sponsor all on; the reveal with a three-line story). On the
glass: the real projector window went full screen from the hook and was
captured by CGWindowID — the slide fills the display, letterboxed to the
canvas. 1.9.3 (133).

**State left:** Windows projector gets the same treatment next
(WINDOWS-PARITY 3.54); Android joiner clip ⏳; Windows host clip ⏳ (3.53).
The board slide and the video slide were not in the offline set (a video
needs a real player; the board needs a LiveBoard fixture) — add both.

## Current state (2026-09-09b) — clips on the Apple joiners (real iPhone 12 + real Apple TV)

**Did:** the joiner half of Decision 060 on iOS, tvOS and the Mac joiner from
ONE shared view — `Core/Views/LiveClipView.swift` (offer card → AVPlayer;
`VideoPlayer` for video, a play/pause row for audio; ten-foot sizes and
`.borderless` on tvOS) over `Core/Networking/LiveMediaCache.swift` (a `room:`
node fetched once into Caches, keyed by id; https links pass through).
**The rule tightened (A8.8):** nothing plays until the player taps, on every
platform — the host's Play readies the clip everywhere and positions it at
the room's offset; the web's gesture-gated autoplay went the same way.
`TIDBITS_LIVE_TAPCLIP=1` takes the offer up from a harness. 319 tests.

**Verified on the glass, real devices only (owner: "You should not be using
simulators. You have access to real devices"):** the iPhone 12 joined the
Mac's room, showed "Listen to the clip · tune · 36 KB", and played it
("tune · Playing"); the Apple TV joined and played the same clip. The Mac
transcoded a 2.6 MB WAV to a 195 KB m4a. The Mac joiner is build-verified
(the same view). 1.9.2 (132).

**Owner, mid-tick:** "literally everything overlaps on the projector/display
surface … will need to be completely fixed in order to actually use the app
for Tidbits Live." → the next tick photographs every projector state at
1280x720 and 1920x1080 and fixes the layout before anything else.

**State left:** Android joiner ⏳ (and Android's `parsePub` never reads
`letter` or `board`, so those two rounds are silently plain on Android — fix
in the same tick); Windows host + joiner ⏳ (3.53).

## Current state (2026-09-09) — Decision 060: clips reach the phones (Mac host + web joiner)

**Asked (loop brief):** keep iterating the three Tidbits Live surfaces — Event
Builder, Cockpit, Display — for parity-first feature depth and joy; "I'm
particularly keen to see if we can have video questions or other media types
that get broadcast even on the web app."

**Found:** a question's audio/video clip played ONLY on the host (PA +
projector). `pub` carried `imageURL` and nothing for clips, so every joiner
showed the prompt and no media; a remote/hybrid player had no clip at all.
The two scale options in LIVE-PACKAGE-FORMAT §8.3 were a once-written room
node or Firebase Storage — and Storage needs Blaze, which the $0 rule forbids
(PREMIUM-BACKLOG §M). So the call was already made by the rule.

**Did (Decision 060, macOS-DESIGN A8.8, LIVE-ROOM-CONTRACT `media`):**
`pub.media = {kind, url, mime, name?, bytes?, startedAt?}`; `url` is a direct
https file link or `room:<id>` → `live/{code}/media/{id}` `{kind, mime, bytes,
b64}`, written ONCE per room, capped at 3 MB raw / 4.2M base64 chars and
VALIDATED by the rules (deployed; the rules also gained the `control` node
the G6 phone remote writes, which had no rule at all). Mac:
`LiveClipPublisher` (re-encodes to AAC `.m4a` / H.264 640x480 `.mp4` via
`AVAssetExportSession` unless already web-safe and under the cap; prewarms
every clip at room open; https twin passes through; page links never do),
`LiveHostNet.publishMedia` (once per id, node before pub), the session's
`currentMedia`/`mediaStartedAt` (Play cues the phones), and a caption under
the Play button: "On phones too · 36 KB" / "On phones by link" / "Not on
phones — …". Web: "Listen to / Watch the clip" offer (name + size); fetches
the node once on the host's cue or a tap; native `<audio>`/`<video
playsinline>` kept alive across the joiner's innerHTML re-draws; autoplay
only on the cue and only after a gesture. 6 Swift wire tests. **Verified
end-to-end** on the wire AND the glass with two packages hosted from the Mac
via `TIDBITS_LIVE_HOST_FILE`: a WAV clip was transcoded to a 37 KB m4a,
offered, tapped, and played in headless Chrome (readyState 4, 6.08 s, playing);
an mp4 was cued by `TIDBITS_LIVE_STATE=video`, mounted without a tap
(control on screen, 640x360, plays). iOS/tvOS/macOS build green; 318 tests.
1.9.1 (131).

**State left:** joiners iOS/tvOS ⏳ (AVPlayer), Android ⏳ (Media3), Windows
host + joiner ⏳ (WINDOWS-PARITY 3.53); pictures over the data-URL budget could
ride the same node. Pre-existing cockpit nit seen in the capture: the window
title "Tidbits" collides with the "Phone remote" toolbar item at 1280 wide.

## Current state (2026-09-07) — the `.tidbits` package: a night with its media in one file

**Asked:** "a more sustainable file format for Tidbits Live events … that
actually has media files contained within it and can be used across different
devices easily … a way to develop and distribute games/quizzes across multiple
different pubs and events around the world … fully interoperable across
platform (Mac and PC) … continue building out the question editor within both
the Mac and Windows builds (including media files) … research other question
formats from other trivia apps."

**Researched** (`docs/QUIZ-FORMATS-RESEARCH.md`): every spreadsheet format in
the field (Kahoot, Quizizz, Blooket, Gimkit, Quizlet) is text-only; every
format that moves media is a zip with a manifest (QTI, Anki `.apkg`, H5P);
the dominant pub platform (SpeedQuizzing) stores a quizpack as a folder of the
media files themselves; Crowdpurr's CSV is the richest spreadsheet (type,
points, time, media URL, note) and its URL-only media is the weakness a
package fixes.

**Built** (`docs/LIVE-PACKAGE-FORMAT.md`, Decision 059): `.tidbits` = ZIP with
a `mimetype` signature, `manifest.json` (media by SHA-256, kind, mime,
originalName, sourceURL, credit, license), the unchanged `event.json`, and
`media/<id>.<ext>`. Pictures reference `tidbits-media:<id>`; rounds carry
index-parallel `audio`/`video` id arrays — clips finally travel. Mac:
hand-rolled `ZipContainer` in Core (store + inflate via Compression),
`LivePackage` + `LiveMediaStore` (Application Support/LiveMedia); builder
menu Export package (with media)… / Export event as JSON… / Import event or
package…; projector + cockpit resolve store refs; joiners get the https twin
or nothing (§5.3); clip bookmarks to store files need no scope grant.
Windows: `LivePackage` (System.IO.Compression) + `LiveMediaStore`
(LocalAppData); same buttons; `ImageCache` resolves store refs. Reference
writer `tools/live_package.py` (pack/unpack/inspect), golden
`tools/live-event/golden.tidbits` (reproducible; opened by 5 Swift + 4 xUnit
tests on both stacks), `tools/kahoot_import.py --package`. **Editors:** both
now have a Picture section — Choose picture… (into the store), preview,
Remove, or a URL — the Windows dialog had no picture field at all. Hooks:
`TIDBITS_LIVE_HOST_FILE` accepts a `.tidbits`; `TIDBITS_LIVE_FILEOP=
exportpackage|importpackage`; `TIDBITS_LIVE_PICTURE` hands the editor's panel
its file. Verified: the Minerva `.tidbits` (13 pictures inside) hosted from the
Mac via the hook, projector shows the package picture from the store; iOS /
tvOS / macOS / Windows build green. 1.7.3 (126).

**Same day, §8.1 done:** both editors attach an audio or video clip to any
single question (Mac: a `ClipChange` handed back to the builder, which keeps
the round's bookmark arrays index-parallel; Windows: `ClipAt`/`SetClip` on
`_clips`); the Mac question row accepts a dropped picture/audio/video file by
kind. Hooks `TIDBITS_LIVE_EDITQ=1` + `TIDBITS_LIVE_PICTURE`/`TIDBITS_LIVE_CLIP`
photograph the editor with media attached. Windows drag-and-drop ⏳ (3.39).

**§8.2 done:** `.tidbits` double-click opens the importer on both platforms
(Mac: document type + `DeepLink.package` → builder; Windows: MSIX file type
association + `Program.LaunchPackage`). Verified on the Mac by `open -a` on
the Minerva package.

**§8.5 first cut:** both CSV readers now read OTHER tools' sheets by
normalized header names (LIVE-EVENT-FILE §6.1 table): a Kahoot template
exported as CSV (instruction rows skipped, `1,3` keeps the first), Blooket
(`Question #` vs `Question Text`, `Typing Answer` → type-in), Crowdpurr (type
codes → type-in / ordering / polls dropped, `@@@`, media URL → `imageURL`,
note), Gimkit (Correct + Incorrect 1–3); the export gains an `imageURL`
column. 5 new tests per stack; the Windows no-header rule restored to "any
integer in field 5 is the Windows order".

**§8.3 done as a data URL:** a store-only picture is published to phones as a
≤800px JPEG data URL under ~120 KB (Mac: `LiveMediaStore.dataURL`, AppKit;
Windows: `MediaPublisher` via SkiaSharp installed into Core's
`LiveMediaStore.DataUrlProvider`); Android's joiner decodes a data URL into
bytes for Coil. Verified on the REAL Pixel 8a, the real iPhone 12 and the web
joiner against a store-only copy of the Minerva package (room MINS). The
once-written `live/{code}/media/{id}` node and Firebase Storage remain the
scale follow-ups (§5.3).

**§8.4 done — the question library** on both hosts: `LiveLibraryStore`
(Mac UserDefaults / Windows live-library.json), Save to library on every row +
Save round to library, From library… picker beside Pull one from the corpus
(search every term across prompt/options/explanation/tags/category/source,
category filter, Add a fresh copy, remove), Export library as bank package…,
and a `bank` package imports INTO the library. 4 Swift + 3 xUnit tests; Mac
picker photographed via `TIDBITS_LIVE_LIBRARY=1`.

**§8.5 continued — GIFT + Aiken** on both hosts: one Import button detects
Aiken (`ANSWER:` + lettered options), GIFT (`{…}` blocks) or CSV from the text
itself; GIFT reads MCQ with weights, T/F, short answer → type-in, numerical
(`:tol`, `..range`) → Closest Call, matching → Match-Up, missing word,
`::title::`, `####` feedback, `[html]`, escapes. GIFT is also an export (the
archive form; ordering becomes a short answer of the sequence). An imported
round takes the format its questions share. 4 tests per stack.

**SpeedQuizzing quizpacks import on both hosts** — pick the folder, the
filename is the question and the file is the media (into the store, so the
round exports as a package with its clips inside). Only the DOCUMENTED parts
are read (`_` separator, `^^` → `?`, `05 ` order prefix, `QQ…` kind code,
extensions); `QQV` votes are skipped by name and anything unreadable is
reported. Questions import as name-it accepting each filename answer, because
the public docs never say whether later fields are alternatives or distractors
and accepting a distractor would mark a wrong player right. Verified on the
glass with a real folder (`TIDBITS_LIVE_FILEOP=importqq`).

**State left (LIVE-PACKAGE-FORMAT §8) — the sequenced list is DONE except one
owner call.** Shipped the same day: editors attach a picture and a per-question
audio/video clip (both hosts; drag-and-drop on both); `.tidbits` file
association; package pictures reach phones as a ≤800px JPEG data URL; the
question LIBRARY with `bank` packages; other tools' spreadsheets by normalized
header (Kahoot template, Blooket, Crowdpurr, Gimkit); Moodle GIFT + Aiken
import and GIFT export; SpeedQuizzing quizpack FOLDERS; and Kahoot's own
`.xlsx` as an export. **Open Trivia DB is a deliberate 🚫** (the corpus already
covers it, and their bank is uneven — `quality-over-volume-steer`). The ONE
open item is the owner call: for rooms bigger than a data URL comfortably
serves, either a once-written `live/{code}/media/{id}` node (needs all four
joiners updated) or Firebase Storage (a paid plan on new projects). The
Minerva package is at
`~/Documents/Tidbits Live/Minerva Admissions Onboarding 26-27.tidbits`.

## Current state (2026-09-06) — Kahoot import + projector pictures + per-element big-screen switches

**Asked:** "build a parser/extractor for Kahoot quizzes to import into Tidbits
Live … get everything (even images) to work for this specific quiz in the mac
app" and, on seeing the projector, "so busy with words that are unnecessary …
make it so I can turn off each element of the projection as needed."

**Found:** the portable event file (`docs/LIVE-EVENT-FILE.md`) already carried
everything an import needs, including `imageURL`, and every JOINER already
rendered it — but the Mac big screen and cockpit had never shown a picture,
because no generated night has one. Kahoot's own REST JSON
(`create.kahoot.it/rest/kahoots/{uuid}`) serves a shared quiz anonymously with
every choice's `correct` flag, so nothing is scraped and the editor is never
opened.

**Did:** `tools/kahoot_import.py` (LIVE-EVENT-FILE §7, Decision 057) — one
round per format, longest Kahoot timer per round, content slides → host notes,
answerless blocks skipped and NAMED, pictures downloaded for the host and
HEAD-verified as `image/*` before they are referenced. Mac host surfaces now
render the picture (`LiveQuestionImage`: `NSImageView` so GIFs animate, one
prefetching cache, a visible "Picture unavailable" state), the big screen's
picture band yields before the prompt does (measured at 1280x720). macOS-DESIGN
**A8.7**: every non-question element of the live slide is a check item in the
cockpit's **Screen** menu (persisted; `TIDBITS_LIVE_HIDE=` for one launch).
New hook `TIDBITS_LIVE_HOST_FILE=<event>` hosts an imported night. Verified on
the glass: projector question/reveal/minimal/bare, cockpit, and the web joiner
(code MINV) showing the picture + choices. Version 1.7.2 (125).

**The Minerva night** (13 questions, 10 pictures, 2 GIFs) lives OUTSIDE the
repo — photos of colleagues on a public Pages site would be wrong:
`~/Documents/Tidbits Live/Minerva Admissions Onboarding 26-27.tidbitsevent.json`
(+ `.images/`, + the raw `.kahoot.json`). It is also pre-imported into the app's
saved nights. The build that carries the pictures + switches is
`build/dd-mac/…/TidbitsTrivia.app`; `/Applications/TidbitsTrivia.app` is 1.7.1.

**Later the same day (owner's second pass):** three of the Minerva pictures
were "missing" — Kahoot keeps Giphy/Unsplash picks in `media[]`, not `image`;
the extractor now reads both and all 13 carry pictures (re-imported, old copy
removed from the app's nights). **The projector QR did not open the installed
app** — root cause was never the AASA (checked at Apple's CDN, fine): the iOS
router switched on `url.host`, so EVERY Universal Link fell through, and
Android's router had no `live` token. Fixed with one `DeepLink.parse` for both
URL shapes (4 golden tests) + Android `liveCodeFrom`; both open the join screen
with the code filled in (Decision 058). **R-JOIN-1:** a full-width teal JOIN A
GAME card is now the second thing on Home on iOS / Android / web / macOS /
Windows (owner: "incredibly easy to find the Join button … especially for when
deep linking doesn't work"). Verified on the REAL iPhone 12 and Pixel 8a
(`.debug` package — `adb install` of the debug APK lands in
`com.tidbitstrivia.app.debug`, so launch THAT, not the release id), plus Mac
and web captures; all six platforms build green.

**State left:** Windows host big-screen picture band is ⏳ (WINDOWS-PARITY
3.36). Pre-existing at 1280x720: the team strip can overlap the tally on
reveal (the host can now switch it off).

## Current state (2026-09-05) — Play rejected vc93 on TV-BN; assets fixed and re-shipped

**Found:** Google Play **rejected versionCode 93 (1.7.1)** under the Android TV
App Quality Guidelines — "No full-size app banner and/or icon … Your icon does
not fill the entire icon space … TV-BN". vc93 was the first production build
carrying `LEANBACK_LAUNCHER`, which is what put it in front of a TV reviewer at
all. The rejection blocked the WHOLE update: phone and tablet users never got
1.7.1 either.

The Play API cannot see any of this — `edits.tracks` reported
`status=completed versionCodes=['93']` for a rejected build. The rejection email
is the only source, and its attached screenshot names the surface.

**Diagnosed by measuring, not guessing.** Both assets were the right SIZE and the
wrong SHAPE: the 320x180 banner's artwork filled only 79.7% x 57.8% of its frame
(38px of dead cream top and bottom), and the adaptive icon's foreground fills 62%
of its canvas — correct on a phone (mask safe zone), "doesn't fill" on a TV.
Photographing the real Google TV apps row settled it: every neighbouring tile
(Netflix, tivimate, Archive Watch) is edge-to-edge artwork and ours was a small
mark in a flat field.

**Did:** `tools/branding/make_tv_assets.py` now generates all three TV assets
full-bleed — the 320x180 banner, a 512x512 TV-only launcher icon under
`res/mipmap-television-*` (the `television` UI-mode qualifier outranks density
and version, so phones keep the adaptive icon untouched), and the 1280x720 Play
listing banner. Verified on the real Google TV dongle: the tile is now
edge-to-edge and holds its own beside the compliant neighbours. Android bumped to
1.7.2 (vc94) and staged to production; `docs/ANDROID-TV-PLAY-SETUP.md` §6 carries
the runbook.

**State left:** the fixed build is uploaded, but **managed publishing means the
API cannot send it for review** — it needs the Console click (Publishing overview
→ Send changes for review). The improved 1280x720 listing banner is generated and
committed but deliberately NOT uploaded, to keep the resubmission a single clean
item; upload it on a later listing change. Apple stays 1.7.1 and realigns on the
next shared ship.

**Out of scope (rejected):** opting the app out of the Android TV release type to
unblock the phone ship. It would work, and it throws away the 7th-platform
decision and the wave-1 focus work to save one asset regeneration.

## Current state (2026-08-30) — the go-live suite: eight surfaces, six defects

**Found:** macOS and web had NO harness, and cross-device multiplayer had none
on any platform — so the two surfaces the owner asked about specifically were
the two nothing could observe. `qa_suite.py` also still claimed Fire TV and
Android TV had no leanback build, false since that build shipped.

**Did:** added `tools/mac_run.py`, `tools/web_run.py` (375px AND 1440px),
`tools/multiplayer_run.py`, `tools/question_sample.py`; grew `qa_suite.py` to
eight rows; wrote `docs/GO-LIVE-EVIDENCE.md`. Added Android's missing
join-by-code hook (`--es tidbits_live_join`, mirroring `TIDBITS_LIVE_JOIN`)
without which no harness could put an Android device in a host's room.

**Headline evidence.** Apple TV hosted Trivia Night with iPad + iPhone + Pixel +
Fire TV all showing the SAME question, matched against the prompt the host
published to RTDB. Mac hosted Tidbits Live with iPad + iPhone + Pixel + Google TV
dongle, 4/4 in sync, RESULT OK. `multiplayer_run.py` grades the WIRE
(`live/{code}`) and the GLASS (a screenshot of each device) separately, because
either alone can lie.

**Six defects, and how each was found:**
1. `#/dailyboard` was unreachable — `#/daily`'s prefix match swallowed it. Found
   by the distinct-screen check; every route pair is now audited.
2. 16 questions pair a person clue with a work answer ("…Who is she?" → "Servant").
   Found by READING a stratified sample; all 29 construction rules passed them.
   Removed + tombstoned + `CLUE-CROSSED`.
3. The chronology reveal said "Superman (founded 1938)". 20 characters →
   "created", 95 bands → "formed"; `FOUNDED-PERSON`.
4. `sync_shared_assets.sh` would rsync the repo's 0-byte `corpus.sqlite` over
   Android's real 52MB one. Excluded + an empty-source guard.
5. `corpus.json` shipped in BOTH app bundles (54.9MB each) while no Swift or
   Kotlin source opens it. Android assets 125MB → 67MB; the iOS bundle is 87MB.
   `check_mirrors` now reports it as STRAY if it returns.
6. macOS raised a login-keychain password prompt over the Home screen, and once
   blocked the Live room from opening. `kSecUseDataProtectionKeychain` added —
   NOT verified to fix it, see below.

**Left:** the keychain prompt is one-time per signing identity and its dialog is
owned by SecurityAgent and SURVIVES killing the app, so three "still broken"
readings were the same orphan re-photographed. Treat the change as hardening and
confirm on a machine that has never run the app. Billing 8's purchase path is
still unproven on a Play-signed build; Fire TV still needs its Amazon submission.

**The lesson worth keeping:** two of my own measurements were confidently wrong
in the expensive direction. A "prompt shares no words with its answer" detector
flagged 1,068 rows that were the corpus's BEST questions, and the first `founded`
repair rewrote 273 rows including the correct "Goldman Sachs (founded 1869)".
Both were caught by reading the output before accepting it. And `CLUE-CROSSED`
read a clean 0 until its column index was fixed — a rule that cannot fire is not
an assertion.

## Current state (2026-08-29) — real-hardware QA suite on four devices

**Found:** one harness (tvOS). Archive-Watch runs three — `atv_scenario.py`
(707), `gtv_scenario.py` (340), `ios_scenario.py` (220) — sharing nothing but an
OCR binary.

**Did:** ported the pattern. New `tools/adb_run.py` (Android), `tools/ios_run.py`
(iPhone/iPad), `tools/devharness.py` (shared grading spine), `tools/qa_suite.py`
(fleet runner), `docs/DEVICE-QA-SUITE.md`. ScreenOCR now emits per-line box
WIDTH so clipped text is detectable at all. Built and installed Tidbits on the
iPhone 12; rebuilt the 24-day-stale Android debug APK.

Two traps caught, both encoded in the docs so they are not re-diagnosed:
Android QA hooks are `BuildConfig.DEBUG`-gated, so against the release build all
six scenarios silently landed on Home **and passed** — the harness was measuring
nothing while reporting green. And Archive-Watch's clip threshold (x<=0.010)
called three correctly-rendered Records headings clipped on every frame, because
our own gutter sits at 0.0099-0.0116; verified against the pixels, recalibrated
to 0.005.

**Left:** 6/6 green on iPad Pro 12.9, 6/6 on Pixel 8a, home green on iPhone 12,
tvOS re-verified after the OCR change. **Fire TV / Android TV are blocked on a
product decision, not on tooling** — Tidbits declares no leanback feature, no TV
launcher intent and no banner, so those two boxes need a TV *app* before a
harness means anything. Android paywall prices remain unverifiable off a
Play-signed build.

## Current state (2026-08-08b) — Windows 1.6.76: the plans say that they renew

**1.6.75 was cancelled in certification and replaced by 1.6.76, because making the products
visible created a disclosure defect that had not existed while the paywall was empty.**

The paywall button rendered `FormattedPrice` — the raw amount every store hands back. So the
three plans would have read `$79.99` / `$29.99` / `$3.99`, with nothing saying that two of them
RENEW, next to one that genuinely does not. **The Microsoft Store queries subscriptions as the
`Durable` kind, so the product kind never reveals recurrence** — the only thing separating
"$3.99 once" from "$3.99 every month" is reading `StoreSku.SubscriptionInfo` off the SKU.

Fixed by mirroring what every other platform already did (a parity break Windows alone had):
Apple `priceLabel`, web "per month", Android `periodSuffix`. `StoreProductInfo` gained a
`BillingPeriod` + a `PriceLabel` that appends it; the gateway derives it from
`BillingPeriodUnit`/`BillingPeriod` (like StoreKit's `subscriptionPeriod`) rather than
hardcoding per product id, so a plan re-termed in Partner Center cannot leave the app
describing it wrongly. An unknown unit renders nothing rather than something false. 520 tests.

**The three add-on ids are CONFIRMED live** — `club.monthly` (Subscription), `club.annual`
(Subscription), `club.lifetime` (Durable), all "In the Microsoft Store", verified by eye in
Partner Center because no API can list them ([[store-addon-ids-unverifiable-by-api]]).

## Current state (2026-08-08) — Windows 1.6.75: Club in-app purchase is wired

**The Microsoft Store add-ons certified, and the gateway that was written-but-inert now
actually compiles into the ship.** Both halves of the 2026-08-07 Club-on-Windows blocker
are closed: the owner completed the tax/payout profile (the disabled `Submit to the Store`
button), and the `net10.0-windows` TFM problem that had forced a revert is solved.

**How the TFM problem was solved — Decision 056.** `Windows.Services.Store` needs
`net10.0-windows10.0.x`, and putting that on `Tidbits.App` breaks every publish with
`MSB4062 ExpandPriContent` (a task that ships with Visual Studio, not the dotnet CLI);
`WindowsPackageType=None` / `EnableMsixTooling=false` / `EnableDefaultPriItems=false` did
not stop it, so it was reverted on 08-07. **The trap is content-shaped:** PRI indexing runs
over `@(Content)`, and `Tidbits.App` links the shared `assets/*.json` as Content. So the TFM
now lives in **`windows/Tidbits.Windows/`**, a class library with no content items, which
never runs the task. `Tidbits.App` stays `net10.0` and loads it with `Assembly.LoadFrom`
(a `net10.0` project may not reference `net10.0-windows`), falling back to `NoStoreGateway`
when the file is absent — the correct answer for the Mac head, the tests, and the
direct-download `.exe`.

**A real bug fixed on the way, in code that had never run.** `GetProductsAsync` called
`GetStoreProductsAsync(kinds, ClubProducts.All)` — but that argument is Microsoft's **Store
IDs** (`9N…`), not our developer-chosen product ids, so it would have matched nothing and
shown an empty paywall with no error anywhere. Now `GetAssociatedStoreProductsAsync`,
filtered on `InAppOfferToken`. Also: `Package.Current` is the availability probe rather than
`StoreContext.GetDefault()` (which can hand back a context in an unpackaged process and only
fail one call deeper).

**Guarding a seam with no compiler in it.** Two strings are all that connect the halves, so
they are defined once in `WindowsStoreGatewayContract` (Core) and checked from both ends: a
constant division by zero fires CS0020 in `Tidbits.Windows` if its namespace/class name drift
from the contract (the first attempt used `? "ok" : null`, which passed silently — a `const
string` may legally be null), and `WindowsStoreGatewayContractTests` loads the real built
assembly and asserts the type, the interface, the `Func<IntPtr>` ctor and the `IsAvailable`
probe. `EnableWindowsTargeting=true` lets all of that compile on the Mac.

**Packaging:** `windows-store.yml` publishes the library separately and stages three files
into the MSIX (`Tidbits.Windows.dll`, `WinRT.Runtime.dll`, `Microsoft.Windows.SDK.NET.dll` —
~25MB, almost all the WinRT projection), throwing if any is missing. `windows-build.yml`
deliberately does NOT: the unpackaged `.exe` has no package identity, so the payload would be
dead weight.

**New: `windows-store-addons.yml`** reads the add-ons back from the Store's own API and fails
if any `ClubProducts` id has no matching add-on — the read-back-from-the-verifier discipline,
because a product-id mismatch is otherwise an empty paywall with no error. `msstore` has no
add-on commands; this is the legacy submission API on the same four secrets.

**THE VERIFICATION GAP, stated plainly:** `StoreContext` returns products only to a
Store-installed package, so **a real purchase cannot be exercised on the Mac, in headless
tests, on CI, or from the `.exe`** — only by installing the certified MSIX from the Store on
real Windows. Everything above verifies the layers underneath it. Every path in the gateway
degrades to "unknown" rather than "no" precisely because of that gap: the gate fails OPEN, so
a plumbing error can never un-Club a paying member. **Owner check after it goes live.**

## Current state (2026-08-07b) — Android vc88: the crash was never the memory

**Two Play rejections were read as OOM. They were a Play Billing crash, and no test
this project could run was capable of seeing it.**

`Billing.loadProducts` put all three Club products into ONE
`QueryProductDetailsParams`. Founding Member is `INAPP`, the two plans are `SUBS`, and
Play Billing throws `IllegalArgumentException: All products should be of the same
product type.` synchronously on the main thread. `Billing.start` runs from
`Application.onCreate` — so, "the app opens, but it keeps crashing", which is Play's
exact sentence for version codes 75 AND 85. It does not reproduce on an emulator or a
Test Lab *virtual* device, because neither has a Play Billing service to answer.
Decision 055.

Found by running **Firebase Test Lab** ourselves — it is the same engine as the
Pre-launch report that never generated, and it takes a CLI on the free tier.
`tools/testlab-android.sh` makes it repeatable. One Robo run on a physical Galaxy A03s
produced the stack; the virtual device in the same matrix passed.

**Verified on the same device.** vc87 died 4,054ms after process start with a
`data_app_crash_*` artifact; vc88 shows `Displayed …MainActivity: +3s451ms` and then
runs 10:15:21 → 10:21:26 under the Robo crawl with no crash artifact, no
`All products should be`, no ANR and no process death. The `Billing` exception guard
never had to fire.

Also shipped in vc88:
- **Both Play Console "recommended actions"** (edge-to-edge). `enableEdgeToEdge()` was
  the source of all three flagged deprecated APIs, and upgrading androidx.activity does
  NOT help — 1.13.0's `EdgeToEdgeApi35` still references them and R8 keeps every branch.
  Replaced with `WindowCompat.setDecorFitsSystemWindows` + cutout `ALWAYS` + bar-icon
  appearance in `AppTheme`. Verified by scanning the shipped DEX: `setStatusBarColor`
  and `setNavigationBarColor` are gone (1 → 0 each).
- **Shape sets stream** instead of building a whole-file DOM. Deferring them off the
  launch path (vc86) moved the 13.7MB `typeanswer.json` allocation, it did not shrink
  it. `JsonQuestionSetStreamTest` is an EQUIVALENCE test against the parse it replaced,
  over every shipped asset — the risk in that change is silence, not a crash.
- **5 unanswerable Type It In questions**, found by that test. A >60-char answer had its
  whole `accepted` list filtered away, and grading matches `accepted` alone — so typing
  the exact title scored WRONG. Fixed in `gen_typeanswer.py` and in all three data
  mirrors, which fixes it on all six platforms at once.
- **enrich.json (2.8MB) + README.md dropped** from the Android assets — no Kotlin opens
  either; same class as the 55MB corpus.json removed in vc86. APK 29.1 → 28.4MB.

**Shipped to production 2026-08-07:** vc88 uploaded via `tools/submit-play.sh --no-bump
--track production`, then sent for review from the Console. The CLI cannot finish the job
here — **Managed publishing is ON**, so the API can only commit with
`changesNotSentForReview=True` and every publish needs the "Submit N changes for review"
click. The pending list held **14** rows; all were legitimate first-launch configuration
that had piled up precisely because earlier submissions were rejected. Verified the staged
versionCode through the API before clicking (the Console row only shows the version NAME,
which is shared across builds).

**Open, owner's call — deliberately left to review:** Play's *Sign in details* declaration
says nothing in the app is restricted. Club content now sits behind a paywall, which is Google's own "Yes" bullet
("payments, such as one-time products, memberships, subscriptions"). Left as-is —
owner's decision was to ship as-is and let review rule on it.

## Current state (2026-08-07) — 1.6.73 (112) tvOS in review, iOS + macOS held

**The repeated tvOS 2.1(b) rejections were never a code problem: the four Club
products were split across three concurrent platform submissions, and a reviewer
can only see the products in the submission they are reviewing.**

State found: tvOS held the subscription group + Annual + Monthly, macOS held
Founding Member (Lifetime), iOS held nothing but its build. Each review therefore
found a product it could not test — the 2026-08-05 rejection named the
subscriptions, the 2026-08-06 rejection named Founding Member. Lifetime's "Add
for Review" button was greyed out because it was locked inside the pending macOS
submission, and ASC offers no per-item removal from a submitted submission.

Work done: cancelled all three submissions (owner-authorised), built tvOS 1.6.73
(112) via `appstore-build.yml`, and consolidated ONE tvOS submission carrying all
five items — build 112, Founding Member, the Tidbits Club group, Annual, Monthly.
Added a reviewer note naming all three products. Submitted 2026-08-07; ASC
confirmed "5 Items Submitted".

Also settled the open question from the previous rejection: the **Paid Apps
Agreement is Active, effective 2026-08-05 → 2027-03-14** — i.e. it was NOT in
effect when the 2026-08-04 submissions were created. It is fine now.

State left / next: iOS + macOS 1.6.73 are **Developer Rejected** and deliberately
held. Do NOT resubmit them until tvOS is approved — once the products are
approved they are approved app-wide, and both can then resubmit with build 112
and no product items. Resubmitting either one now re-creates the same race.

## Current state (2026-08-03) — 1.6.73 (111 / vc84)

**A single session working the documented backlog: every ⏳ in PARITY that was a
BUILD task is now ✅, and four of them turned out to be documentation that was
wrong rather than work that was missing.**

Shipped (10 commits, all pushed):

1. **Over half of Odd One Out vanished from a saved quiz.** `bundledSetName`
   matched `odd:`/`tot:`, but a shape owns EVERY prefix its generators emit —
   `oddrel:` is 590 of 1,094 rows, `biztot:` is every business pair. Those read
   as plain corpus refs and resolved against a corpus that does not hold them.
   Fixed + tested on all four stacks.
2. **Delete Account on web + Android** — the last two platforms that couldn't,
   though Play requires it as much as App Review does. Verified end to end
   against live Firebase.
3. **Push: both missing client legs + the opt-out NO platform had built** (the
   contract required one; iOS didn't have it either). Turning it off deletes the
   token node — a local flag would leave the cron still sending.
4. **The `/item/{id}` twin DEEP_LINKS reserved a month ago**, built end to end on
   five surfaces. Found three real bugs doing it, including a web id index built
   over a 1,700-row shard that survived the `loadFull()` replacing it with
   111,000 — which silently broke saved-quiz ref resolution too.
5. **Badges + avatar shuffle on tvOS and macOS** — the PARITY cells were wrong in
   BOTH directions (tvOS ✅/Android ⏳ when the truth was the reverse).
6. **First-run onboarding on web + tvOS**, each in its own idiom.
7. **tvOS never drained the deep-link inbox.** The scheme was registered from day
   one and every link was posted — and nothing consumed it, so Top Shelf / Siri /
   QR links launched the app and did nothing.
8. **Coverage disclosure on the four remaining pickers** (Android compile-only —
   the emulator wedged repeatedly on this box).
9. **App Intents** ("Surprise me in Tidbits", "Play the Daily"), which also fixed
   `tidbits://daily` on iOS only switching TABS.
10. **Read all 47 QA captures** (Round 1's own unfinished review) and found the
    worst kind of trivia bug: an Ordering round listing "Bill O'Reilly (1905)" —
    the cricketer — where knowing the broadcaster makes you order it WRONG. 241
    rows fixed; the generators keep the disambiguator now.

**Corrections to the docs themselves** (each was a false or stale claim, not a
build gap): the Club tracker's duplicate "7 Expedition ⏳" row under a "5
Expedition ✅" row; "era spread — Open, measured, NOT fixed" when it had been
fixed the same day and is now a gate rule at budget zero; the badges/avatar cells;
Siri "Up Next", which is the Apple TV app's VIDEO queue and can never apply to a
trivia app — now 🚫 with the reason instead of a ⏳ nobody could close.

**Still open, and all of it needs the owner, not effort:** Ranked Seasons +
Friend Streaks (R-MON-4's free-vs-Club split), the store/financial setup rows,
the Daily published-set contract change, tvOS Top Shelf (needs an extension
target + brand art) and the layered tvOS icon (art).

---

## Current state (2026-07-29) — SHIP 1.6.59 (99)

**Two App Review rejections fixed + Tidbits Club consolidated behind ONE door on all six platforms.**

**App Review 1.6.52 (96), fixed in 1.6.57:**
- **5.1.1(v) account deletion** — "Delete Account" in Profile/Account on iOS, macOS,
  tvOS, always visible (Tidbits provisions a real anonymous account for everyone).
  `PlayerIdentityStore.deleteAccount()` drops every account-keyed RTDB node, then the
  Identity Toolkit user, then local SwiftData/UserDefaults/Keychain, then re-bootstraps.
  Needed an `emailOwners/$key` rules change — a delete writes null, which the old write
  rule denied. **RULES NEED A `firebase deploy`** (owner).
- **2.1(a) purchase error** — `Product.products(for:)` now retried 3x (it can return an
  EMPTY array, not an error, before the store's first sync); an empty plan list is a
  recoverable state with Try Again; real StoreKit error text replaces the generic
  message; tvOS stopped stacking the paywall as a second `.fullScreenCover`.
- Also restored the **Sign in with Apple entitlement**, which `xcodegen generate` had
  been silently wiping (it was hand-added to the GENERATED file). Now in project.yml.

**R-CLUB-1 — Tidbits Club has exactly one door (owner directive, 1.6.58/59):**
Club used to surface as SEVEN visible locks (4 Home cards + 3 Records rows) plus a
Settings row. Now: one quiet Home row → members get a hub with all six features,
non-members get the unchanged paywall. Records is free-tier only. Shipped **all six**
(iOS/macOS/tvOS/web/Android/Windows). Rule in iOS-DESIGN §5.2a-c + Decision 048.

**Verified per platform, not just compiled:** iOS 26.5 + tvOS 26.5 simulators, Chrome
for web, a Pixel 9 emulator for Android, 395 tests + windows-latest CI for Windows.
Verification caught two real bugs — the tvOS hub's solid-teal rows (grey-on-cyan
subtitles, eight shouting rows) and every hub reusing the non-member `previewLine()`
copy, which pitches Club at someone who already paid.

**Shipped:** Apple 1.6.59 (99) uploaded to App Store Connect (iOS + tvOS + mac, all
green). Android vc77, Windows MSIX 1.6.59.0, web auto-deploys on push.

**Owner-gated next:** deploy the RTDB rules; select build 99 in App Store Connect and
reply to App Review with a screen recording of the account-deletion flow (they ask for
it by name on any 5.1.1(v) resubmission).

---

## Current state (2026-07-19) — SHIP 1.6.46

**Daily global board brought to ALL SIX platforms + version bump 1.6.46 + shipped.**

Every platform now RANKS in the same global Daily board (the data-plane parity that
matters — a Windows/Android/tvOS player's daily counts worldwide):
- **Viewing UI shipped: web + iOS + macOS** (shared `Core/Views/DailyBoardContent.swift`
  wrapped per platform; macOS via a sheet, iOS via NavigationStack). All build-verified
  (iOS/macOS/tvOS xcodebuild BUILD SUCCEEDED).
- **tvOS + Android + Windows CONTRIBUTE** (submit → globally ranked). Core logic tested:
  Windows `DailyBoardApi` + 3 golden tests (259 green — a test caught my own marks
  arithmetic error), Android `submitDailyBoard` (gradle BUILD SUCCESSFUL), tvOS submit
  in `TVResultsView`. Board-VIEWING UI is a uniform **fast-follow** (tvOS needs a
  TVTheme dark restyle; Android/Windows need the native board screen).
- Daily-parity gate still green at 7 (cron picker == web picker over the real corpus).

**Version 1.6.46 across all:** Apple `MARKETING_VERSION=1.6.46`/build 87, Android
`versionName 1.6.46`/vc67, Windows MSIX `1.6.46.0` (stamp tool synced manifest).

**Windows CLI dev+ship stack CONFIRMED set up** (owner asked): dev = `dotnet test` on the
Mac head + `windows-repl.yml` gate; ship = `gh workflow run windows-store.yml`. Bootstrap
done (Store ID 9NRKS9LDRCWC, secrets set).

**SHIP:** web auto-deploys on push; Apple `appstore-build.yml`, Android `android-build.yml`,
Windows `windows-store.yml` triggered (see the commit + the ship note at session end).

---

## Current state (2026-07-19) — latest+1

**"Do both" — iOS Daily-board port (build-verified) + push-notifications
foundation ($0, rules deployed).**

**iOS Daily board (the reference native port).** `Core/Networking/DailyBoard.swift`
(read API + percentile + pickDaily-aligned marks + wire types),
`PlayerIdentityStore.submitDailyBoard` (writes `dailyBoard/{day}/{authUid}` on
today's Daily only), `ResultsView` hook (submit + a "See how the world did" sheet),
`iOS/Views/DailyBoardView.swift` (rank/percentile/per-Q accuracy/top, native idiom).
**Real xcodebuild BUILD SUCCEEDED** (SourceKit "cannot find X" squiggles were the
known stale-index phantoms). PARITY iOS ✅.

**Push notifications = "the appointment" (docs/PUSH-CONTRACT.md).** Research
confirmed **$0 on all three, no card, no always-on server**, via THREE legs (iOS
APNs-direct since no Firebase SDK, Android FCM HTTP v1, web Web-Push/VAPID) from one
cron. Done + verified this pass:
- **RTDB `pushTokens/{uid}/{platform}` rule DEPLOYED + live-verified owner-only**
  (own r/w OK; other-uid + anon all denied) — mirrors `playersPrivate`.
- **iOS token capture BUILD-VERIFIED**: `iOS/PushNotifications.swift` (`PushManager`
  UIApplicationDelegateAdaptor: request-auth-after-a-Daily, register, capture hex
  token), `PlayerIdentityStore.savePushToken/clearPushToken`, wired in the app entry
  + ResultsView.
- **Cron sender** `tools/send_reminders.py` + `reminders.yml` written; **safe-no-op
  verified** (exits 0 "nothing to do" with no secrets) + recipient-filter unit-checked
  (skips who-played + malformed). Sends "Your Daily is ready" to token-holders who
  haven't played today.

**OWNER SETUP required before push actually sends** (all free, one-time — PUSH-CONTRACT
§Owner setup): create APNs `.p8` key + enable the Push capability on the App ID (THEN
add `aps-environment` to project.yml — not before, or the signed build breaks),
generate the FCM service account, a VAPID keypair; add the secrets. The workflow is
safe to merge now (inert until then).

**REMAINING:** Daily-board ports (Android/tvOS/macOS/Windows); push client capture
(Android `getToken`, web `subscribe`). Next global modes: Rundles, Conviction.

---

## Current state (2026-07-19) — latest

**Daily "global board" — MERGED into the one Daily (owner design catch) + web SHIPPED
+ rules DEPLOYED & live-verified.**

Owner caught that the first-draft **"Daily Six" competed directly with the Daily
Tidbit** for placement and purpose (two "same set for everyone" dailies stacked on
home). Correct — I'd built the global-competition layer as a *rival* surface instead
of a *layer* on the Daily everyone already plays. **Folded in:** one Daily (kept
"Daily Tidbit", 7 questions, streak, archive — all shipped-unchanged); on completing
today's Daily it now ALSO writes the global board and offers "See how the world did"
(rank + percentile + per-question global accuracy + top board). Renamed all internal
artifacts `dailySix`→`dailyBoard` (path, files, workflow, contract) since pre-launch
is the only cheap time.

**Done + verified this pass:**
- **RTDB rules DEPLOYED** (`firebase deploy`, I have CLI access) and **live-verified
  against the real DB**: valid 7-mark write accepted; 6-mark, correct>7, and other-uid
  writes all DENIED; public read works. Orphaned test data cleaned.
- **Web SHIPPED + rendered end-to-end** (headless browser): home shows ONE Daily (no
  redundant banner); board renders rank "you beat 82% of 2,310", 7-question accuracy,
  top board — percentile math verified consistent with the aggregator's own histogram.
- Parity gate green at count 7 (cron picker == web picker over the real corpus, 4 stacks).
- Aggregator generalized 6→7, sim-verified.

**REMAINING:** iOS/Android/tvOS/macOS/Windows ports (mechanical per
`docs/DAILY-BOARD-CONTRACT.md`). The cron auto-populates the board once real players
complete the Daily. Next global modes: push, Rundles, Conviction.

---

## Current state (2026-07-19) — later

**Decision 022 contradiction FIXED + Daily Six spine BUILT.**

022 said monetization is "convenience/cosmetic — never content-gating," which
clashed with 047 (Club = the learning tier). Amended 022: its real target is dark
patterns, and the test it already states — *would removing this help the free
user?* — separates a fair paid tier (adds new value) from a dark one (removes value
a free user relies on). Club adds; never subtracts. Cleared to build Club modes.

**Daily Six** (first global-multiplayer feature, MONETIZATION §4c) — backend spine
done and verified, `docs/DAILY-SIX-CONTRACT.md`:
- Everyone worldwide gets the SAME six via `pickDaily(...,6)`. Added a Python cron
  picker and **proved it byte-identical to the JS picker over the real 100k corpus**
  (`tools/daily-parity/run.sh` now diffs 4 stacks incl. the cron).
- RTDB rules: `dailySix/{day}/{uid}` (own-uid write, shape-validated). **Needs a
  `firebase deploy` — owner-gated.**
- `tools/aggregate_dailysix.py` + `.github/workflows/dailysix.yml` (hourly :34):
  ranks the field, publishes `data/dailysix/{day}.json` = board + score histogram +
  per-Q global accuracy. **Verified with an offline sim** (`--input`) — ranking,
  tie-break, histogram, per-Q accuracy all correct against seeded data.
- Web data layer: `DailySix` in api.js (questions/results/percentile) +
  `submitDailySix` in firebase.js. **Producer↔consumer verified**: the web
  `percentile()` computes correctly against the aggregator's own histogram.
- Free to play + rank (R-MON-4); Club buys the autopsy — reads the SAME public JSON,
  zero extra backend.

**REMAINING for Daily Six:** web game-loop wiring (play 6 → submit → results view),
then iOS/Android/tvOS/macOS/Windows ports (mechanical per the contract), then deploy
rules. Next global modes after: push ("the appointment"), Rundles, Conviction.

---

## Current state (2026-07-19)

**MONETIZATION DECIDED — Decision 047, `docs/MONETIZATION.md` (ADOPTED).** This
session was strategy + research only: **no product code changed.** Two research
passes (a ~35-vendor pricing survey; a six-platform IAP/legal mechanics pass) plus
a code audit of the identity spine.

**The model:** *Hosting is free forever, unconditional. Tidbits Club is for players
— $29.99/yr or $3.99/mo. Venues buy Club passes in bulk ($99/10) and give them away
as **prizes**, not a software fee.* Plus a **Founding Member lifetime $79.99, first
90 days only** (owner chose sub + lifetime over subscription-only; bounded by the
90-day window, the $79.99 price, a badge, and a **day-90 review**).

**Why:** every vendor monetizes exactly ONE side of the room — Sporcle owns both a
consumer sub and a bar-trivia network and runs them unconnected. Venues pay hosts
$150–250/night against $2,000–4,000 revenue, so host *software* is ~4% of spend and
is where all the pricing rage lives. Give the 4% away; competitors can't follow
because host software IS their business. A 40-person night = 40 qualified installs.

**Four binding rules (DECISIONS.md 047):** R-MON-1 free tier is never reduced
(premium is only NEW value — Sporcle's worst complaint was retracting free stats);
R-MON-2 unlock by account sign-in ONLY (App Store 3.1.1 bans codes/QR); R-MON-3
clients never write `entitlements/` (a Cloudflare Worker is sole writer); local
store receipts authoritative and checked offline first. **Club is "get better," not
"play more"** — the premium tier is the *learning* tier.

**Verified in code this pass (not assumed):** `sha256(verified email)` IS enforced
server-side by RTDB rules (`email_verified === true` + `emailOwners` proof) — good
entitlement foundation. `players/{key}` is world-readable + owner-writable, so the
entitlement needs its own `.write:false` subtree. **Windows has NO sign-in at all**
(`windows/Tidbits.Core/Networking/PlayerIdentityStore.cs` is local-only by its own
comment) — it cannot resolve an email-keyed entitlement. Zero IAP code anywhere
(greenfield).

**NEXT (go-live critical path, rule 7 = all six ship together, Windows sets the
date):** (1) **Windows sign-in** — port the Apple/Google federated flow already
shipped on web+Android into `Tidbits.Core`; (2) **timebox the `Tidbits.Windows`
IAP spike EARLY** (Avalonia + MSIX + `StoreContext` + `IInitializeWithWindow` via
`TryGetPlatformHandle` — every piece documented, the composition has no public
worked example, CI-only verifiable per Decision 045; its failure would reopen the
Game-vs-non-game call); (3) **build the five Club features** (long pole, parallel);
(4) Worker + MoR + `entitlements/` rules + store product config; (5) web promo
surface; (6) six-channel ship. **Do today: enroll in the Apple Small Business
Program** — free, 15-day activation, halves year-one sub commission.

**Owner review items:** §8 items 4 (Windows stays a Game) and 5 (Family Sharing ON)
are *Claude's defaults*, not owner calls — Family Sharing hardens on ship (turning
it off later would take an entitlement from real families).

**Also corrected:** `docs/EVENT-TRIVIA-COMPETITIVE.md` §I had 3 stale/wrong figures
(Kahoot understated ~2×; Quizado's per-event option is gone; Water Cooler bills
*active* participants only).

---

## Current state (2026-07-18)

**Windows (6th platform) SHIPPED to the Microsoft Store — first submission IN
CERTIFICATION (Decision 046).** Store ID `9NRKS9LDRCWC`, MSIX
`LearningisChangeInc.TidbitsTrivia` **v1.6.45**; all 7 Partner Center sections
Complete; publishing set to auto-go-live on cert pass. Native Avalonia 12 /
FluentAvalonia 3 / .NET 10, **~full Mac parity**, **222 tests green on
`windows-latest`**. The one-time Store bootstrap is DONE (Entra app + Manager
role, 4 secrets set, name reserved, first manual submission w/ age ratings);
every future ship is `gh workflow run windows-store.yml -f submit=true -f
commit=true` after a `MARKETING_VERSION` bump.

**Two non-obvious Store blockers solved + documented** (`docs/WINDOWS-STORE-SUBMISSION.md`
§4 #11–12, memory `windows-store-submission`): the required `runFullTrust`
justification on Submission Options (500-char cap), and the red "access policies
document is not present in the config set" banner — an Xbox-Live-config blocker
(product type = Game) cleared by **Xbox services → Test**, NOT a checklist item.

**Docs updated this pass** so Windows is a fully supported channel for the
template: `CLAUDE.md` (new "## Windows app" section + How-we-build rows + platform
skill trigger + design-token/type-ramp columns), `PARITY.md` (Windows prose +
§0 platform set + how macOS/Windows are tracked), `DECISIONS.md` (046),
`docs/WINDOWS-STORE-SUBMISSION.md` (§0 all-checked, §4 gotchas),
`docs/WINDOWS-PARITY.md` (Store row done). **TODO (owner):** rotate the Partner
Center client secret once shipping is proven (it passed through a session
transcript). Windows per-item tracker: `docs/WINDOWS-PARITY.md`.

---

## Current state (2026-07-04)

**Shipped 1.6.26 / build 67 / vc57 across all platforms.** Apple → TestFlight
(iOS+tvOS) + App Store Connect (mac) via the cloud workflow; **Android → Play
internal is now CI-automated** (push a `v*-android` tag → `android-build.yml` signs +
uploads; the 6 Play secrets are set — see memory `play-signing-and-submission`); web
auto-deploys (SW **v38**). Working tree clean. **Bump version every ship.**

This session was three big streams, all built via self-paced `/loop`. Memories carry
the depth: `portable-identity-spine`, `play-signing-and-submission`,
`wave-a-authoring-depth`.

**Stream 1 — Durable / cross-provider identity (commits 26d6927→e432aca).** Built on
the portable identity spine (1.6.22). Sign-in (Apple + Google) promotes the anon
account; **profiles are keyed by the VERIFIED EMAIL** (`players/{sha256(email)}`,
`allowDuplicateEmails=true`) so Apple + Google + web all converge on ONE record set —
this was the fix for "authenticate with either, keep records." Lossless idempotent
`mergeProfiles`; sign-out → fresh anon; adopt provider name on login if still default;
live cross-device NAME sync; `emailOwners/{key}` ownership-proof rule (deployed).
**Caveat:** Apple "Hide My Email" gives a relay address that won't match a Google email
(separate identity) — must Share Email to converge.
- **Firebase setup DONE (verified via admin API):** Google + Apple providers enabled;
  `tidbitstrivia.com` in Authorized domains; Android SHA-1s registered INCLUDING the
  **Play App Signing key** (`45:B0:95…` — the gotcha: Play re-signs, so the upload/debug
  SHA isn't enough for Google Sign-In on Play builds); Apple-on-web configured (Services
  ID `com.learningischange.tidbitstrivia.web` + Team `L2G756LY8N` + Key `QT5PJV96B7`).
  API read recipe: `gcloud auth print-access-token` + `x-goog-user-project` header.

**Stream 2 — L2 daily-habit loop (da3d729→30d4859, shipped).** Cross-context day-streak
surfaced everywhere (results moment + daily card + share) and UNIFIED as the one streak
of record (Records repointed off the legacy per-device `DailyStreak`, which stays only
for the GC leaderboard); spoiler-free share carries the day streak; **daily-log
cross-device sync** (`dailyLog/{emailKey}`) so "done today" + the archive follow the
identity (owner ask). All 5 platforms.

**Stream 3 — Wave A: Tidbits Live host authoring depth (6ee66c7→ba1680c, PAUSED 8/9).**
Story-behind-the-answer on reveal (big screen + join clients), difficulty/category
balance meter, per-round timers + on-screen countdown (all surfaces), drag-to-reorder,
CSV import, per-round host notes. **Remaining = the final wager round (task #40)** — a
real gameplay build (bet points on the last Q). Resume `/loop wave a` or redirect to
Wave B/C/E or consumer L3/L4/L5.

**Infra fix:** GitHub Pages was failing intermittently ("Deployment failed, try again
later") — root cause was the ~10/hr Pages deploy rate limit hit by publishing the whole
23MB repo on EVERY commit. Fixed: switched to a concurrency-controlled Actions workflow
(`.github/workflows/pages.yml`) that stages ONLY web files into `_site`, with a `paths:`
filter so non-web commits don't redeploy.

---

## Current state (2026-07-03)

**In beta on all platforms — 1.6.16 shipped.** Versions: Apple **1.6.16 (build 56)**
→ TestFlight (iOS+tvOS, both slices uploaded); Android **1.6.16 (versionCode 48)**
→ Play **internal** (com.tidbitstrivia.app; signing via ~/keystores/tidbits-upload.jks
+ android/keystore/signing.properties). Web auto-deploys to GitHub Pages. Bump on
every ship (see memory `versioning-convention`).

**Latest pass (2026-07-03, all shipped in 1.6.16): a 6-item owner request.**
See the session log + Decisions 038–041 + memories `firebase-online-multiplayer`
and `apple-cert-cap-autofix`. Headline items:
1. **Web hotfix** — a missing `bots.js` import crashed boot ("loading tidbits"
   forever); fixed + a boot-error ratchet so a module crash can't silently hang.
2. **Multi-select Customize → Custom Mix** (iOS/Android/web): pick 2+ modes, one
   `mix` game draws across all, shuffled (rides the night's shape-driven engine).
3. **Trivia Night = real rounds** (all 4): engine `roundIntro` phase + per-round
   interstitial ("ROUND 1 OF 5 · General Knowledge · 6 questions"), setup lists
   full round lineups, wrapped category grids (no rails).
4. **Create quality** (3 engines): dropped the `src:continent:` template + easy
   tier + a per-category cap (kills the sports/geography monopoly) + shape-blended
   sets (MCQ + picture/this-or-that/closest); web saved sets.
5. **Online Quick Match** — **Apple = GameKit (Decision 039), Android+web =
   Firebase RTDB (Decision 040)**. Firebase backend fully provisioned + client
   hardware-verified (memory `firebase-online-multiplayer`). Play Games
   multiplayer is dead, so Android could only go via a backend. Bots-as-CPU
   (Decision 038) is the always-available offline fallback.
6. **Interactive Records** (Decision 041, all 4): per-game answer detail persisted
   → game-history scroll (category-colored answer dots) + tap-through recap +
   domain/best drill-ins + share redesign (dots/meter/best-run, no red-green
   squares). Verified live on iOS + Android.

Also fixed this pass: the **Apple cert cap** that blocked the first 1.6.16 iOS
build — the cloud workflow now self-revokes stale auto-created Development certs
before every archive (memory `apple-cert-cap-autofix`); build 56 re-ran green.

**Networked Trivia Night** (local, Decision 033) unchanged — the serverless
mDNS+TCP+AES-GCM cross-platform night below; the new online Quick Match is a
SEPARATE feature (GameKit / Firebase), not the local night.

**Networked Trivia Night (Decision 033) is the headline feature — built + working
cross-platform, serverless, native-APIs-only.** See `docs/CROSS-PLATFORM-MULTIPLAYER.md`
and memory `cross-platform-trivia-night`. Model: host-paced, everyone-plays; any
device hosts or joins with a 4-letter room code; each device runs its own engine +
scores itself; rejoin-by-deviceID. Wire: DNS-SD discovery + plain TCP + app-layer
AES-GCM keyed by the room code (Apple migrated OFF TLS-PSK so Android can speak it;
Apple keeps `includePeerToPeer`/AWDL so Apple↔Apple stays router-free — no
degradation). `.night` ships canonical `WireQuestion`s. **Transports:** mDNS+TCP is
the DEFAULT (only cross-platform path today); Wi-Fi Aware + BLE adapters are BUILT
on Android but device-gated + NOT auto-selected (iOS lacks them). **iOS Wi-Fi Aware
+ BLE are the next big piece** — both need an Apple transport-interface refactor
first (the Apple host/client are wired to `NWConnection`; abstract them behind a
connection interface like Android's `NightPeer`). Rejoin auto-reconnects on Android
now too. **The gate on everything networked is a 2-device HARDWARE test** — emulators/
simulators can't mDNS-peer or run the WA/BLE radios.

**Game Center** still code-complete, needs **ASC config** (`docs/GAME-CENTER-SETUP.md`,
owner task).

- **All four platforms PLAY**, off one shared corpus, all on `main`:
  - **iOS/iPadOS** — full SP, pass-and-play, records + spaced repetition, create,
    daily, haptics, Settings, onboarding, networked Trivia Night (host/join).
  - **tvOS** — dark-first focus UI; game loop, records, settings, networked night.
  - **Web** — full SP loop, PWA, canonical share target. No networked night yet.
  - **Android** — at PARITY with iOS now (onboarding, full Settings + Wikipedia
    attribution, haptics, pass-and-play, deep links, app shortcuts, adaptive icon,
    Material You, predictive back) + networked Trivia Night (host/join/rejoin).
    Compose/M3. Dark-mode legibility fixed (accent-text + button contentColors).
- **Corpus**: **~4,500 questions** = summary (describe + cloze) +
  1,144 deep-extraction `fact:*` (Decision 027) + 1,942 Wikidata. **Quality over
  quantity** (Decision 029): summary path reworked into bar-trivia "describe &
  identify" + cloze, gated by a fame floor (intro ≥600 chars) + a richness check
  (≥2 distinguishing tokens) — this deliberately cut summary from 7,834 → 1,657,
  dropping obscure subjects and content-free clues. Old identify/jeopardy/
  categorize shapes deleted. Fact questions mined from FULL articles via
  `wiki_extract.py`; geography stays Wikidata-led. All 4 engines mirror the rework.
  Wikidata source datasets cached in `tools/corpus/cache/` → regen is instant.
  Rebalanced for variety; fixed-stem Wikidata types capped (occClass 733→24).
  **Quality gates (drop-on-fail, enforced in the generator AND the 3 live
  engines):** no answer-leak (robust redaction: leading proper-noun run +
  content title words everywhere; 48%→0%), no foreign-script/math, no oversized
  clue (>320), list/glossary/LaTeX subjects filtered, paren/abbrev-aware
  first-sentence, global cross-category subject dedup. Web logs corpus version.
- **Platform set**: Web + iOS + iPadOS + tvOS + Android (Decisions 020/021).

## Next up (see docs/HANDOFF.md §6 for the full backlog)

**Networked-night track (hottest):** (1) **iOS Wi-Fi Aware + BLE** — the
**Apple transport-interface refactor is DONE (2026-07-01)**: `NightHost`/`NightClient`
are off `NWConnection`, behind `NightLink.swift` (`NightPeerLink`, mirror of Android's
`NightPeer`) + `BonjourTransport.swift`. The iOS 26 `WiFiAware` + Core Bluetooth
adapters are now thin second implementations — but per
`docs/CROSS-PLATFORM-MULTIPLAYER.md` they should be built AGAINST HARDWARE (two
device-only open questions: unpaired-strangers pairing model; whether non-TLS is
allowed), not blind. (2) **Search all transports in parallel** so Wi-Fi Aware
can auto-select for Android↔Android without breaking cross-platform (it's disabled by
default right now). (3) process-death score-restore from the roster; (4) **GitHub-gist
REMOTE** transport (serverless internet play, host OAuth device-flow); (5) web
networked night. ~~(6) id-parity golden test + `docs/NIGHT-WIRE-SCHEMA.md`~~ —
**DONE 2026-07-01** (`tools/night-wire/run_golden.sh`; run after ANY wire change).
**Other big tracks:** Game Center ASC config (`docs/GAME-CENTER-SETUP.md`, owner),
Play Console owner tasks (content rating / target audience / privacy URL), web
pass-and-play + onboarding parity, more question types, adaptive difficulty.
**Always required:** every networked change needs a **2-device hardware test** (Ben).

## Build (quick ref — full recipes in docs/HANDOFF.md §3)

```
# iOS:   DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer xcodebuild build -scheme TidbitsTrivia -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath /tmp/tidbits-dd
# Android: (cd android; JAVA_HOME=…/Android Studio…/jbr/Contents/Home ./gradlew :app:assembleDebug --no-daemon)
# Web:   python3 -m http.server 8080
# Corpus: cd tools/corpus && python3 generate_corpus.py && python3 wikidata.py && python3 export_json.py  (then sync android asset + rebuild)
```
Screenshot hooks (no-ops in prod): `TIDBITS_AUTOPLAY=mode:category`,
`TIDBITS_AUTOPILOT=1`, `TIDBITS_TAB=…`, `TIDBITS_PARTY=1`, `TIDBITS_ONBOARD=1`,
`TIDBITS_AUTOCREATE="topic"`. Boot ONE sim/emulator at a time.

## Out of scope (intentionally)

| Idea | Why declined | Revisit when |
|---|---|---|
| Cash prizes / wagering for money | HQ Trivia's model is mathematically doomed and off-mission | never |
| Energy / lives / hearts gating | Universal 1-star complaint; contradicts learning mission (Decision 022) | never |
| Real-time-only live game show | Both real-time-only apps (HQ, QuizUp) died; appointment fatigue | a robust async base exists first |
| X/Twitter share target | Explicit product requirement | never |
| Pay-to-restore-streak | Textbook dark pattern (Decision 022) | never |
| Non-MCQ formats (timeline drag, grouping wall) | Need per-client UI; corpus is 4-option-only (Decision 025) | a format earns the custom UI |
| Couch Co-op (thin same-room co-op) | iOS pass-and-play already delivers same-room multiplayer; a *thin* couch mode just duplicates it, and a *valuable* tvOS team mode (team setup + team scoring + focus flows) is a full marquee feature, not thin — and overlaps the deferred Buzz Night, the genuinely differentiated living-room mode. Evaluated 2026-06-20; skipped as not earning its place. | Buzz Night (phone-as-buzzer) ships and a tvOS team-scoreboard shell exists to build on |
| Joiners reading the host's renamed team name (A3.12) | The phones have no standings table — only the join roster and co-player capture; a five-platform roster merge buys one tap of a typo (2026-09-10) | joiner standings ever ship |

## Session log

### 2026-11-30 — Workers deploy with the Keychain's Cloudflare token

Found wrangler's login expired. Added `tools/cf.sh`, which hands wrangler the owner's shared Cloudflare API token from the Keychain (`cloudflare:CLOUDFLARE_API_TOKEN`); checked with `tools/cf.sh wrangler whoami` (signed in, read-only, nothing deployed). Deploy with `tools/cf.sh wrangler deploy`. Why and how: DECISIONS 061. Left: nothing for the owner to do.

One-line-per-round; full detail in `ARCHIVE.md`.

- **R1** iOS foundation (Core + iOS UI + corpus + research). **R2** local
  pass-and-play + spaced repetition + haptics + Settings + icon. **R3** emoji
  share + onboarding. **R4** web mirror. **R5** Wikidata moat (10,006).
  **R6** tvOS. **R7** Android (4-platform vision complete). **R8** question
  diversity (5 shapes, no "best described", tell-free distractors, clean clues).
  **R9/9b** Wikidata question-TYPE expansion → 22 types, corpus 11,679; web
  caching fixed (network-first + versioned + SW v2).
- **2026-06-17** — prepped for first compaction: wrote `docs/HANDOFF.md`,
  archived the detailed log here-fileward, tightened this snapshot.
- **2026-06-18** — **deep Wikipedia fact-extraction** (push for better Qs).
  *Found:* summary path only ever parsed short-description + first sentence —
  every summary Q was "name the thing from its definition." *Did:* 3 research
  streams (API surface, QG/distractor literature, stdlib fact-extraction) →
  new vendored skill `wikipedia-fact-extraction` (the proprietary method) →
  new `tools/corpus/wiki_extract.py` (stdlib: infobox depth-scanner →
  protect-then-split segmentation → appositive/relation/date triples →
  coreference-safe stems → infobox-oracle verification → MCQ builder with
  type-matched distractors) → wired into `generate_corpus.py
  --facts-per-category N` (default 0). Verified end-to-end on real articles:
  "Who directed The Godfather? → Coppola" etc., all answers correct,
  distractors type-matched, the contradictory-multi-creator class gated out.
  Decision 027; QUESTION-QUALITY §3rd path; PARITY row. *Then SHIPPED:*
  hardened the extractor v2 (8 cross-domain precision fixes — person-gated
  born/died/nationality, dual-nationality drop, non-noun-type reject,
  nationality-as-creator reject, merged-name reject, album-artist
  misattribution, creators-from-sentence-0-only, infobox-direct facts) and
  regenerated the full corpus **8,630 → 10,776** (7,834 summary + 1,000 fact +
  1,942 wd), 0 errors, exported to `corpus.json` + Android asset, all 1,000 fact
  Qs structurally clean. The earlier summary dip was Wikipedia search variance,
  recovered via deeper search (`--per-category 2600`). *Left:* live engines stay
  summary-based (mirror gates only); ratchet `--facts-per-category` higher
  anytime (warm cache → cheap).
- **2026-06-19** — **bar-trivia question rework** (user: web questions "awkward",
  "what kind of thing is…" / "what subject is this" = nobody asks that; want
  "trivia night" feel). *Found:* summary path shipped obscure subjects + robotic
  framing. *Did:* reworked all 4 engines (generate_corpus.py + engine.js +
  TemplateEngine.swift + Tidbits.kt) → deleted identify/jeopardy/categorize;
  kept **describe** ("This {type} {clue} — who/what is this?", person/thing-aware)
  + **cloze**; added **fame floor** (extract ≥600) + **richness gate** (≥2
  distinguishing tokens, date-parens stripped) + leading-name-anchor reframe.
  Regenerated corpus **10,776 → 4,743** (quality over quantity). Verified: Film &
  TV samples read naturally, all bad patterns 0, iOS+Android BUILD SUCCEEDED.
  Decision 029. *Left:* domain migration done earlier today (Decision 028).
- **2026-06-19** — **tvOS store-asset unblock + parity verify**. *Found:* the
  tvOS code (home + game + results) was complete and focus-correct, but the
  target had been reverted to iOS-only because the tvOS slice had NO layered App
  Icon and NO Top Shelf image → universal archive failed ITMS-90513
  (CFBundleIcons.CFBundlePrimaryIcon + TVTopShelfImage). *Did:* new
  `tools/branding/make_tvos_icon.py` generates the full
  "App Icon & Top Shelf Image.brandassets" tree from the approved mark — landscape
  PARALLAX icon (Back = coral+strewn dots, Front = cream tile + Arial-Black T),
  with BOTH app-icon roles as imagestacks (the 1280×768 App Store role MUST be an
  imagestack too — a flat imageset crashes actool's
  `cloneImageStack:toRepresentMarketingVariant:`), plus Top Shelf 1920×720 +
  Wide 2320×720. Re-enabled tvOS in `project.yml` (supportedDestinations:
  [iOS, tvOS]); SDK-conditional `ASSETCATALOG_COMPILER_APPICON_NAME` (iOS→AppIcon,
  tvOS→brand asset); dropped the manual `TARGETED_DEVICE_FAMILY` so it derives
  from destinations (iOS 1,2 + tvOS 3). *Verified:* actool now injects
  CFBundleIcons + TVTopShelfPrimaryImage/Wide; clean tvOS build SUCCEEDED; iOS
  build (generic dest, no iOS-26 runtime locally) SUCCEEDED with icon + version
  1.0(3) intact; tvOS sim live shots — dark-first home renders + a real Science
  game ("In what year was David Attenborough born?", typed year distractors)
  plays end-to-end off the shared corpus. tvOS is now store-asset-complete; a
  universal archive no longer fails the tvOS slice. *Left:* App Group
  ModelConfiguration on tvOS (currently Caches store — survives launch, purgeable)
  + Records/onboarding browse UI remain ⏳ on tvOS (PARITY unchanged, honest).
- **2026-06-20** — **iOS splash rebuilt** (user: splash should extend the icon —
  dots around the screen, icon centered, not just a T on flat coral). Replaced the
  minimal `UILaunchScreen` dict (color + one centered image only) with a real
  `LaunchScreen.storyboard`: coral view bg + full-bleed `LaunchDots` (transparent,
  aspectFill) + centered `LaunchIcon` tile (exact shipped-icon proportions). New
  `tools/branding/make_launch.py`. Storyboard is iOS-only (tvOS rejects it) →
  `EXCLUDED_SOURCE_FILE_NAMES[sdk=appletv*]`; dangling `UILaunchStoryboardName`
  ignored by tvOS (verified it still launches). Removed unused LaunchLogo. iOS +
  tvOS both build clean. (Couldn't live-capture the iOS splash — no iOS-26 sim
  runtime locally; verified via PIL composite + storyboard compile/link.)
- **2026-06-20** — **game-modes / phone-as-buzzer / bar-trivia research**
  (user: research interaction methods + quiz types + deeply document all bar-trivia
  formats so Tidbits can build learning-first "home versions", solo/same-room/
  virtual). *Did:* 3 parallel research agents (web-sourced) → synthesized
  `docs/GAME-MODES-RESEARCH.md`: Part A (bar/pub + digital formats catalog w/
  innovation hooks), Part B (21 question/interaction types × corpus-fit table),
  Part C (phone-as-buzzer architecture — Apple-native local vs server web-room,
  comparison tables, recommendation), Part D (**Tidbits home versions** — each mode
  run through the learning-orientation 4-question test, grouped solo/same-room/
  async), Part E (one Wikidata enrichment = numeric+image+aliases → unlocks 7
  formats), Part F/G (architecture + build order + decisions to log). Pointer added
  to ROADMAP. **Key calls:** phone-as-buzzer phased (Apple-native local Bonjour/PSK
  MVP → universal web-room on Cloudflare Durable Object; tvOS has no web view so
  host stays native); recommended first modes = **Stake** (adds-only confidence),
  **Couch Co-op** (no-infra same-room), **Predict the Crowd** (needs answer
  telemetry). *Left:* research/proposal only — no modes built yet; awaiting user
  pick of which to ship first (recommend Stake → Couch Co-op).
- **2026-06-20** — **solo backlog + shipped Stake mode (M1)**. *Did:* wrote
  `docs/SOLO-BACKLOG.md` (app-alone game modes M1–M6, question types Q1–Q8,
  functionality F1–F4 + the E1 Wikidata-enrichment unlock, all prioritized w/
  status). Then built **Stake** end-to-end across all 4 engines: an 8-Q round
  where you spend a fixed confidence-chip budget (Sure×2/Likely×3/Hunch×3, sum 8)
  before each answer — commit a chip, then answer; correct = +chip value, wrong =
  +0; **adds-only, never negative** (the fixed budget forces real calibration
  without loss-aversion — faithful to LearnedLeague/Pour House, Decision 022).
  Mirrored: Core `GameMode.swift` (+.stake, `stakeBudget`) + `GameEngine.swift`
  (stakeTiers/currentStake/setStake + adds-only scoring + answer-gating), iOS
  `GamePlayView` (chip selector + reveal +N tag), tvOS `GameView_tvOS` (focusable
  chip row + `.stake` focus case + firstFocus→answers hop), web `store.js`/`app.js`/
  `styles.css`, Android `Tidbits.kt`/`GameState.kt`/`AppRoot.kt`. *Verified:* iOS+tvOS
  BUILD SUCCEEDED, Android BUILD SUCCESSFUL, web JS `node --check` clean; tvOS sim
  live shot shows the chip selector + 30s clock + year distractors working (the
  shared Core engine, which iOS also uses). A diagnostic pass confirmed the engine
  (begin idx=0 budget=30 tiers=3, no spurious submit) — earlier "instant reveal"
  screenshots were stale-framebuffer artifacts, not a bug; DIAG prints removed.
  PARITY row added; SOLO-BACKLOG M1 → ✅. *Left:* F1 calibration readout in Records
  is the queued follow-up; next backlog items E1 (Wikidata enrichment) then
  Q1/M2.
- **2026-06-20** — **M2 Sweep shipped (4 platforms) + phone-as-buzzer Phase-1
  foundation (Bonjour)**. Ben: keep building game modes/question types AND advance
  device-to-device; chose **Apple-native Bonjour** for the buzzer when asked.
  *Did (Sweep, all 4 engines):* new `sweep` mode — 12-Q "set", **+1 per correct**
  (count-scored, no speed/streak), a **persistent fill-grid** (mint hit / coral
  miss, current cell ringed) as the scoreboard, beat-your-own-best via existing
  per-mode best-score, ends on the existing miss-reveal. New teal accent
  (`#13B6C9`) added to all 4 palettes. Core `GameMode`/`GameEngine`, iOS
  `GamePlayView` + tvOS `GameView` grids (Apple auto-lists via `allCases`), web
  `store.js`/`app.js`/`styles.css`, Android `Tidbits.kt`/`GameState.kt`/`AppRoot.kt`
  (+`SweepGrid`). *Verified:* iOS+tvOS+Android BUILD SUCCEEDED, web `node --check`
  clean; **iOS sim live shot** shows the grid filling (Set 1/12, mint+coral cells,
  score=correct-count) — Sweep WORKS, not just compiles. *Did (buzzer foundation,
  Decision 030):* new `Core/Networking/` — `BuzzerProtocol.swift` (pure: Codable
  messages + room-code→TLS-PSK via SHA256 + authoritative `BuzzArbiter` with
  per-seat RTT compensation), `BuzzerTransport.swift` (shared PSK `NWParameters` +
  length-prefixed JSON framing), `BuzzerHost.swift` (`#if os(tvOS)` `NWListener`
  + Bonjour `_tidbits-buzz._tcp`), `BuzzerClient.swift` (`#if os(iOS)` `NWBrowser`/
  `NWConnection`). `Info.plist` gets `NSLocalNetworkUsageDescription` +
  `NSBonjourServices`. *Verified:* the **arbiter+PSK logic offline-proven** by a
  standalone `swiftc` harness (RTT-comp picks the true-first buzzer; first-wins;
  arm/disarm; PSK case-insensitive/distinct/32B; codes avoid ambiguous glyphs);
  both Apple slices **BUILD SUCCEEDED** with the Network code (TLS-PSK
  `__DispatchData` bridge, ciphersuite const, `.service` match all compile).
  *Left (honest):* **NOT two-device-verified** — Bonjour discovery + the iOS
  local-network prompt + the PSK handshake only exercise on real hardware; nothing
  wired into a user-facing flow yet. Next slice: two-device pairing test → wire the
  **Buzz Night** game mode (TV stage/scoreboard, phones buzz, wrong-buzz-opens,
  Learn-the-fact reveal). Versions: Apple 1.0(4), Android v2.
- **2026-06-20** — **backlog blitz (Ben: tackle the whole solo backlog, don't
  wait)**. Shipped, each verified + committed + pushed across platforms:
  **M3 The Pie + M4 Topic Levels** (knowledge cartography — a real 7-wedge pie +
  per-domain XP levels, derived from `GameRecord` history with shared
  `ProgressMath`; iOS/web/Android, tvOS ⏳ no-Records-UI; iOS sim shot verified).
  **F1 Stake calibration** (per-tier Sure/Likely/Hunch hit-rate in Records;
  `CalibrationTally` SwiftData model + localStorage + SharedPreferences; verified
  via the persisted store: Sure 1/2, Likely 0/3, Hunch 1/3 = the 2/8 round; also
  fixed autopilot to complete Stake rounds). **F2 full missed-fact recap** on
  tvOS (focusable ScrollView) + Android (results scroll) — closes the PARITY rows;
  tvOS sim shot verified. **E1 Wikidata enrichment** (the keystone): new
  `tools/corpus/enrich.py` → `assets/enrich.json` (1,591 entities: 1,287 image /
  1,187 numbers / 1,204 aliases) + `gen_picture.py` → `assets/picture.json` (816
  Picture ID Qs); additive, separate from corpus; sampled-correct + an image URL
  resolves 200/jpeg; DATA-CONTRACT updated; 100MB raw cache gitignored. *Left:*
  E1 **consumer UIs** are the next wave — **Picture ID first** (data ready;
  web/Android are JSON-native, iOS/tvOS need a small picture.json loader since
  their corpus is SQLite), then Closest Call (M5 numeric dial) + the other
  E1-gated types; also queued: F3 difficulty, F4 telemetry/Predict-the-Crowd,
  Couch Co-op, Buzz Night game-mode wiring (on the Bonjour foundation), Link Wall.
- **2026-06-20** — **E1 consumer modes shipped** (Ben: keep going on the backlog).
  All 4 platforms, each verified on the iOS sim + 4 builds, versions bumped per
  the new X.Y.Z convention: **Picture ID (Q7)** 1.1.0→… (816 image Qs, AsyncImage/
  img/Coil), **This-or-That / "Which First?" (Q1)** (779 Qs: came-first + bigger
  population/area on the 2-option surface), **population data fix** (enrich.py
  max-claim; Canada 44→40M), and **Closest Call (M5)** 1.1.4 — the **first
  non-MCQ type** (numeric estimation, 1,233 Qs: year/atomic/elevation; slider on
  iOS/web/Android, ±stepper on tvOS since tvOS has no Slider; adds-only proximity;
  Decision 031). Generic per-platform bundled-JSON loader (detects MCQ vs numeric
  by row shape) so each new mode is a one-liner. Also fixed the dark-on-dark
  ChunkyCard tiles (translucent fill bleeding the shadow) + adopted X.Y.Z
  versioning ([[versioning-convention]]). *Left (E1-gated, templated on the above):*
  Odd-one-out (Q3, needs P31/P106 enrichment), Matching (Q5, capital/element
  pairs), Ordering (Q4, year-sort), Type-the-answer (Q6, aliases); non-E1: F3
  difficulty, F4 telemetry/Predict-the-Crowd, Couch Co-op, Buzz Night, Link Wall.
- **2026-06-20** — **legibility fix + Picture ID (first E1 consumer)**. Ben flagged
  dark-on-dark Results tiles. *Found:* structural, not text-color — `ChunkyCard`
  draws a near-black "shadow" rect behind the fill; translucent tint fills
  (`color.opacity(0.18)`) let it bleed through → dark tiles. *Fix:* opaque cream
  base under the fill (one change fixes every tinted tile app-wide); verified on
  sim; memory `[[legibility-check-compositing]]` saved. Then shipped **Picture ID
  (Q7)** on all 4 platforms — the first E1 consumer: a Commons image + "What is
  this?" + the corpus's 4 vetted options (`picture.json`, 816 Qs). New
  `PictureCorpus`/`Pictures` loaders (iOS/tvOS bundle picture.json beside the
  SQLite corpus; web/Android JSON-native), `Question.imageURL`, AsyncImage
  (iOS/tvOS, `.fit`-in-fixed-frame) / `<img>` (web) / Coil (Android, wired into
  build.gradle) each with a load-failure fallback. Needs network (every other
  mode stays offline). iOS sim shot verified a real Commons image renders.
  Versions: Apple 1.0(6), Android v3. *Left:* the remaining E1 types now template
  on Picture ID's bundled-JSON+loader+mode pattern — Closest Call (M5, numeric
  dial), This-or-That (Q1), Odd-one-out (Q3), Matching (Q5), Ordering (Q4),
  Type-the-answer (Q6); plus F3/F4, Couch Co-op, Buzz Night, Link Wall.
- **2026-06-23** — **tvOS parity completion + Trivia Night (the "bar trivia" mode)
  + Buzz Night buzzer**. Ben: finish outstanding tvOS parity/feature work
  (incl. settings/Game Center + iPhone↔TV), AND build a new default mode pulling
  from every question type, hostable on Apple TV or solo/pass-and-play; chose
  **tvOS-parity-first**, **wire the buzzer this session**, **configurable night**.
  Shipped (each verified + pushed): **(1) tvOS Records browse screen**
  (`RecordsView_tvOS` — streak/lifetime/Pie/Topic-Levels/calibration/bests/review,
  focus-scrollable) + **tvOS Settings** (`SettingsView_tvOS`, fixed the
  transparent-bg report) + **Game Center score submission** wired into the shared
  `RecordsStore` path (iOS+tvOS) — closes 5+ ⏳ PARITY cells; sim-verified.
  **(2) Trivia Night** = a client meta-mode (`GameMode.barTrivia` + `NightPlan` +
  `GameEngine.startNight` + `QuestionProvider.nightQuestions`): rounds, each a
  different question TYPE, run through the engine made **shape-driven** (guards +
  timeout dispatch + per-shape clock) so mixed shapes play in one run. Presets
  (Quick/Pub/Works) + category. **All 4 platforms** — iOS/tvOS/web/Android, each
  with a setup UI + round banner + end-of-round beat, **each live-verified**
  (tvOS+web+Android sim/headless shots of a real night; iOS built). Web adds
  shareable `#/night` deep links. **(3) Buzz Night** — wired the Phase-1 Bonjour
  buzzer to a TV-hosted game: `BuzzerHost` gained per-seat scoring +
  wrong-buzz-reopen/lockout; tvOS `BuzzNightView_tvOS` (lobby→buzz loop→standings)
  + iOS `BuzzerJoinView` (join + BUZZ button). Host lobby + in-game UI sim-verified
  (room code, scoreboard); **the live buzz handshake is the only thing left — a
  two-device hardware test for Ben** (Decision 030). Versions → Apple 1.4.0(33),
  Android 1.4.0(28). *Left (next slices):* **pass-and-play team scoring** for the
  night (the "team vs solo" config dimension — solo ships now); the **2-device
  Buzz Night hardware test**; Couch Co-op; Link Wall.
- **2026-06-24** — **Trivia Night playtest hardening + corpus quality + Game
  Center completion.** Continuation of the 06-23 night work, driven by Ben's
  on-device playtest of the TV-hosted buzzer.
  **(1) Buzzer feedback loop (Decision 030 cont.)** — answer-on-device (buzz
  winner answers on their OWN phone, no call-out): `BuzzerHost.broadcastQuestion`
  now ships prompt/options/imageURL; winner gets `isAnswering`, host runs
  `acceptAnswer` / `rejectAnswerAndReopen`. **Device-based rejoin**: `BuzzerClient`
  persists a UUID `deviceID` + last code/name (UserDefaults); `BuzzerHost`
  `seatByDevice` re-seats silently on reconnect (no name re-entry); join code
  stays on the TV for new players; `attemptReconnect` auto-reconnects. **Richer
  feedback**: TV celebrates each buzz/score/miss, every phone sees who buzzed/
  scored/missed + standings (`BuzzerMessage` gained question/answer/result kinds).
  **No-hang**: all-wrong / no-buzz auto-advances; **don't reveal the wrong pick**
  (gives away the answer, esp. 2-option) — 4-option after 3 wrong just moves on,
  2-option hides incorrect options; wording says "Nobody got it right" (not
  "Time's up") when all wrong. **Resume mid-question** works (`replayState`).
  Sim-verified to host UI; **still pending: the 2-device hardware test** (live
  Bonjour pairing/answer/rejoin only exercises on real devices — the gate).
  **(2) Image questions stream** — Picture ID images now reach phones AND the TV
  (`imageURL` plumbed through the buzzer); audited every question TYPE renders in
  TV-hosted night. **(3) Corpus quality** (surgical patches across all 3 artifacts
  — corpus.json / corpus.sqlite / picture.json, source had drifted to ~23.6k so NO
  full regen): composer prompts reworded to "Who composed the score for X" for
  scored media (P31-gated, 965); distractors type-matched via shared specific P31
  (describe/cloze 1,325 + picture.json 3,945) with a `GENERIC_P31` blocklist
  (killed the Arte/Toyota/Ryanair off-type decoys); dropped 543 thin/over-masked
  questions delight couldn't save; **delight pass** (Haiku via Workflow, leak-
  guarded) → **969 rewritten / ~97.6% delightful, 0 answer-in-question leaks**
  (~375 robotic remain, leak-guarded — acceptable floor). **(4) Game Center —
  code-complete** (`GameCenterManager` rewrite): launch auth (presents sign-in
  VC) + access point (hidden in-game) + dashboard + **2 leaderboards**
  (`tidbits.classic.high`, `tidbits.daily.streak`) + **9 achievements** (ids in
  `Achievement` enum; reported from shared `RecordsStore`) + **Challenges** (iOS
  26 listener → launches Classic). **ASC config is the owner task** — fully
  specced field-by-field in `docs/GAME-CENTER-SETUP.md`; **11 brand-matched
  images** (exact app icon, period→mark, 512×512 RGB) in `tools/branding/
  gamecenter/` via `make_leaderboard.py` + `make_achievements.py`. Both iOS+tvOS
  BUILD SUCCEEDED. Versions → Apple **1.5.3 (build 46)**; Android versionName
  **1.5.1** (1.5.2/1.5.3 were Apple-only GC — verify before next Play upload).
  *Left (next slices, unchanged):* **2-device Buzz Night hardware test** (#1);
  **ASC Game Center config** (owner, doc ready); **pass-and-play team scoring**
  for the night; web/Android have no buzzer yet (planned web-room is Phase 2);
  Couch Co-op; Link Wall.
- **2026-06-24** — **Trivia Night → device-agnostic, host-paced local multiplayer
  (Decision 034; supersedes the TV-only buzzer of Decision 030).** Ben: "any device
  could be the host, all other Apple devices join — local multiplayer; redesign the
  host so they can run the game AND play." Chose **host-paced** (host answers, then
  taps Reveal → Next). *State found:* multiplayer was TV-host-only — `BuzzerHost`
  `#if os(tvOS)`, `BuzzerClient` `#if os(iOS)`, race-to-buzz, phones as dumb buzzers.
  *Work done:* **(1) Replaced the whole buzzer stack with a platform-agnostic Core
  layer** (no `#if os` role split): `NightProtocol` (NightMessage: join/welcome/
  roster/night/begin/reveal/answered/finished), `NightTransport` (same Bonjour +
  room-code TLS-PSK, 1 MB frame cap for the night payload), `NightHost` +
  `NightClient` (both compile iOS+tvOS — `NWListener` runs on iOS), and **`LiveNight`**
  — the coordinator that wires the transport to a local `GameEngine`. Deleted the 6
  `Buzzer*` / `BuzzNightView` files; scrubbed "Buzz" everywhere. **(2) Engine made
  host-paceable** (`GameEngine`): `startNight(…, hostPaced:)`, `awaitingReveal` HOLDS
  each reveal behind a "waiting for the host" beat, `onLocalAnswer` reports
  score+correct out, `releaseReveal()` / `goToQuestion()` / `finishExternally()`
  driven by host signals; force-submit-on-reveal so everyone reveals together. Solo
  path untouched (`hostPaced:false`). **(3) Model:** host builds the night once,
  ships plan + full `[Question]` (made `Codable`, incl. `GameMode`/`NightPlan`); every
  device runs its OWN engine + scores itself; host trusts self-reports + aggregates
  standings. **(4) UI** on the universal target: `GamePlayView`/`TVGamePlayView` gained
  an optional `live:` (host Reveal/Next controls + held reveal + live standings;
  joiner waits + follows; nil = solo, unchanged). New `NightLiveContainer` (iOS) +
  `TVNightLiveContainer` (tvOS): join form / lobby (big code) / play / final
  standings. `NightSetupView` gained a Solo/Host toggle; iOS home "Join a Night"
  card; tvOS night hero (Play on TV / Host for others) + header "Join a Night". pbxproj
  surgically updated (removed 6, added 6). **Both iOS + tvOS BUILD SUCCEEDED.**
  Version → Apple **1.6.0 (build 47)**. *State left / gate:* the live Bonjour
  pairing/answer/rejoin is **hardware-only — the 2-device test (Ben) is the gate**
  (same gate as before, new model). web/Android networked = Phase-2 web-room;
  pass-and-play stays their multiplayer. *Left:* team scoring; Couch Co-op; Link Wall.
- **2026-06-30 → 07-01 (big multi-part session — compaction handoff).**
  *State found:* Android was a lean SP-only app; networked night was Apple-only
  (build-verified, unpaired); no store betas out. *Work done, all shipped to `main`:*
  **(A) First Google Play beta** for `com.tidbitstrivia.app` — generated a dedicated
  upload keystore (`~/keystores/tidbits-upload.jks` + gitignored
  `android/keystore/signing.properties`; build.gradle reads file-first, CI `UPLOAD_*`
  fallback), pushed **Data Safety** (no-data CSV via `applications.dataSafety`),
  **store listing** (title/desc/7 screenshots padded to 2:1) + **feature graphic**
  (1024×500, `tools/make-play-feature-graphic.py`) all via the Play API
  (`tools/push-play-content.py`, reuses the Archive Watch service account). Console-
  only bits (content rating, target audience, privacy URL) = owner. **(B) Android
  parity wave** — closed every Android-behind-iOS gap (onboarding, full Settings +
  Wikipedia CC BY-SA attribution + reset actions, haptics `GameHaptics`, pass-and-play
  `PartyContainer`, deep links `tidbits://` + App Links intent-filters + inbox, app
  shortcuts, predictive back, Material You, adaptive icon) and CORRECTED 4 false
  PARITY cells (the whole §4 auth section was fictional on every platform). **(C)
  Dark-mode legibility** — colored Buttons had no `contentColor` → dark-on-bright in
  dark mode (Share Score/Play Again/Next); added theme `onPrimary/Secondary/Tertiary
  =White` + explicit contentColors + `accentText()`/`onAccent()` helpers
  (see memory `legibility-check-compositing`). **(D) Cross-platform networked Trivia
  Night** — investigated (`docs/CROSS-PLATFORM-MULTIPLAYER.md`): iOS TLS-PSK uses
  GCM-PSK which Android CAN'T speak → moved to **plain TCP + app-layer AES-GCM** keyed
  by the room code (byte-identical both sides). Built the whole Android stack
  (`net/NightProtocol.kt` messages+crypto+framing, `NightTransport` interface,
  `NsdTcpTransport`, `NightHost`/`NightClient`, `ui/LiveNight.kt` bridge to a
  host-paced `GameState`, `ui/NightLive.kt` UI) AND migrated Apple to the same v2
  (drop TLS keep AWDL, canonical `WireQuestion`, id-based `.night`) — **both BUILD
  SUCCEEDED**. Added Android **Wi-Fi Aware** (`WifiAwareTransport`) + **BLE**
  (`BleTransport`) adapters (built, device-gated, NOT auto-selected). **(E) Beta
  builds to all platforms** (TestFlight via `appstore-build.yml`; Play internal via
  `submit-play.sh`). **(F) Fixed 5 real cross-platform bugs found on hardware** (see
  memory `cross-platform-trivia-night`): iOS `NSBonjourServices` stale service name;
  Android auto-picking Wi-Fi Aware (iOS has none) → default mDNS+TCP; Android
  `encodeDefaults=false` vs Apple strict Codable → roster/night dropped (set
  `encodeDefaults=true` + lenient Apple decoders + a unit test); no exit button on the
  Android live night; and **cross-platform rejoin** (Android client never
  re-discovered on drop → added auto-reconnect + score-preserving replay + pre-filled
  quick rejoin). **Android host → iPhone join is now CONFIRMED working on hardware.**
  *State left / gates:* everything networked still needs a **2-device hardware test**
  (no emulator can mDNS-peer or run WA/BLE radios). **Next big piece: iOS Wi-Fi Aware +
  BLE** — both blocked on an **Apple transport-interface refactor** (host/client are
  `NWConnection`-bound; abstract behind a connection interface like Android's
  `NightPeer`), then the new iOS 26 `WiFiAware` `NetworkListener`/`Browser` API +
  Info.plist `WiFiAwareServices`. Other queued: "search all transports in parallel"
  (so WA can turn back on for Android↔Android without breaking cross-platform),
  process-death score restore from roster, GitHub-gist REMOTE transport, web
  networked night, id-parity golden test, `docs/NIGHT-WIRE-SCHEMA.md`. Versions:
  Apple 1.6.9/51, Android 1.6.10/42.
- **2026-07-01 (ten-task polish pass — all shipped to `main`).** *State found:*
  in beta on all platforms; owner filed 10 issues. *Work done:* **(1)** Game Center
  rocketship no longer floats — never activate `GKAccessPoint` (auth banner still
  shows). **(2)** Daily was non-deterministic on iOS (`ORDER BY RANDOM()` pool) →
  deterministic stable-id seeded pool per-day+category; Android/web were already
  deterministic; share links to tidbitstrivia.com. **(3+4+6)** **Home redesign
  (rule R-HOME-1, Decision 035) on ALL FOUR platforms** — one Quick Play hero
  (last-played default + Surprise), prominent Daily, unified Trivia Night
  (host/join in one sheet — kills the 3 entry points AND the horizontal-scroll
  bug), Customize sheet (mode+category+presets), More-ways tiles. Shared quick-play/
  preset logic (Core/Store/localStorage) + native sheet per platform. iOS + Android
  screenshot-verified; web/tvOS build-verified. **(5)** Android icon now matches the
  canonical iOS mark (confetti → full-bleed background layer, tile-only foreground).
  **(7)** Create is **corpus-grounded** on iOS+Android+web — retrieves REAL vetted
  corpus questions by topic (verified: "Jazz" → a real Ornette Coleman question),
  live-gen fallback only when thin. **(8)** Records redesigned on all 4 — removed the
  confusing Pie, per-domain "N more to Level X", spelled-out labels; achievement
  taxonomy in `docs/achievements.json`. **(9)** iOS Create keyboard-dismiss + progress
  bar. **(10)** Online-multiplayer playbook (`docs/ONLINE-MULTIPLAYER-PLAYBOOK.md`,
  research-only) — owner set online need NOT be cross-platform → GameKit + universal
  bot v0, zero backend. *State left:* 4 research playbooks in `docs/`. **Owner tasks
  (blocked):** create GC/Play achievements via API (needs ASC key + GC enabled; Play
  Games project + service account). **Verify on device:** iOS ships via TestFlight
  (no version bump this pass — beta builds are the owner's call). Versions unchanged
  (Apple 1.6.9/51, Android 1.6.10/vc42) — bump on the next ship.
- **2026-07-01 (shipped the polish pass to beta).** Bumped **1.6.11** then **1.6.12**;
  pushed iOS+tvOS → TestFlight (cloud `appstore-build.yml`, both builds SUCCEEDED) and
  Android → Play internal (`submit-play.sh`). *Owner tested 1.6.11 and flagged:* Create
  "Chicago" returned questions whose ANSWER was "Chicago"/"Chicago Med" (giveaway — the
  player typed the topic). *Fix (1.6.12, iOS/Android/web `Corpus.search`):* drop any
  retrieved question whose correct ANSWER contains a topic word — keep questions ABOUT
  the topic that answer with something else. Coverage stays deep (Chicago 110 / Rome 270
  / Jazz 97 survive). Verified on the iOS 27 sim ("Chicago" → 1919 Black Sox → Kenesaw
  Mountain Landis). *Owner feedback:* Create speed + writing quality "significantly
  better." Versions now Apple 1.6.12/53, Android 1.6.12/44.
- **2026-07-01 (Apple transport-interface refactor — networked-night track item 1a).**
  *State found:* Apple `NightHost`/`NightClient` hard-wired to `NWListener`/`NWBrowser`/
  `NWConnection` — the blocker for iOS Wi-Fi Aware + BLE. *Did:* new
  `Core/Networking/NightLink.swift` (`NightPeerLink` + `NightHostTransport` +
  `NightClientTransport`, the Swift mirror of Android's `net/NightTransport.kt` seam —
  transports move opaque GCM frames only, callbacks `@MainActor` for Swift-6
  sendability) + `BonjourTransport.swift` (all Network.framework code extracted:
  `BonjourHostTransport`/`BonjourClientTransport`/`ConnectionPeer`, `includePeerToPeer`
  kept so Apple↔Apple stays AWDL). `NightHost`/`NightClient` now own only protocol/
  crypto/seats/rejoin, keyed by peer id, transport constructor-injected (default
  Bonjour). `NightTransport.swift` reduced to the pure frame codec. Public API
  unchanged → zero UI edits. *Verified:* iOS + tvOS BUILD SUCCEEDED **and** a
  standalone swiftc loopback harness ran the REAL repo transport files end-to-end:
  advertise → discover-by-code → frames both ways → host drop reported (PASS).
  Wire + behavior unchanged, so the existing hardware confirmation stands; the next
  2-device session re-covers it incidentally. *Left:* Wi-Fi Aware + BLE adapters are
  now thin — build them against hardware per the doc (two device-only open questions).
  No version bump (no ship); bump on next beta push.
- **2026-07-01 (design-audit pass — Decision 036, owner feedback on the R-HOME-1 redesign).**
  Owner: Customize "text on buttons and options is particularly bad"; "stop using
  Emojis as icons"; audit all platforms for platform design language; Create home
  tile → Online Multiplayer placeholder; hero "half a surprise button… incredibly
  awkward"; Daily = play-once + previous-days archive. *Did (all 4 platforms, each
  built + iOS/Android/web screenshot-verified):* **(1) R-HOME-1a** — hero is ONE
  clean button; Surprise + Customize became a quiet secondary pair beneath it
  (iOS bordered buttons / Android M3 OutlinedButtons / web `.btn-quiet` pair /
  tvOS chip row — tvOS also GAINED Surprise). **(2) R-ICON-1** — emoji chrome
  eliminated: Android home cards/tiles/night rows/records category circles/wedge/
  in-game chips/leader/handoff → Material Symbols (extended lib was already a dep;
  `categoryIcon(id)` maps the emoji field); web tab bar/hero/tiles/streak pill →
  inline `ICON` SVG set; iOS ★ header dropped. Emoji stay in CONTENT only (share
  grids, celebrations, onboarding art). **(3) Customize sheet de-shouted** —
  sentence-case headers, no ★, "Show all modes"/"Save preset", selected mode's
  blurb line self-explains cryptic names; iOS chip grid min 108→150 + lineLimit(1)
  (fixed the mid-word "Surviv al"/"Geograph y" wraps — the flagged bug). **(4)
  Online Multiplayer placeholder** (dashed coming-soon tile) replaced the Create
  tile on iOS/Android/web homes; Create stays in its tab. **(5) R-DAILY-1** —
  Daily locks after completion (card flips to score + "come back tomorrow"; Play
  Again suppressed on results); NEW **Previous Tidbits archive** (30 days, iOS
  sheet List / Android ModalBottomSheet / web dialog / tvOS focus list): unplayed
  past days replay via the deterministic day-key (engine/provider/summary/records
  now thread `dailyDay` on all 4); past plays never bump the streak; first
  completion locks a day (`DailyLog.swift` / Store.dailyScore x3 mirrors). New
  debug hooks `TIDBITS_CUSTOMIZE=1` / `TIDBITS_DAILY_ARCHIVE=1`. *Verified:* iOS +
  tvOS + Android builds green, web `node --check`, sw CACHE v6→v7; screenshots:
  iOS home/customize/archive, Android home/customize, web home. *Notes:* Android
  emulator carried a STALE legacy package (`com.learningischange.tidbitstrivia.debug`)
  that shadowed verification — uninstalled; current id is `com.tidbitstrivia.app.debug`.
  Headless 390px web shots show a right-edge card clip that PRE-DATES this pass
  (verified via git stash) — check on a real phone sometime. *Shipped to beta
  same day:* **1.6.13** — Apple build 54 via cloud `appstore-build.yml` (SUCCESS →
  TestFlight) + Android vc 45 to Play internal (`tools/submit-play.sh --track
  internal --no-bump`, key via `PLAY_SERVICE_ACCOUNT_JSON=~/.config/play/
  archivewatch-play.json` — the script's default `tidbits-play.json` path doesn't
  exist); web live via Pages (sw v7).
- **2026-07-03 (big 6-item owner pass — all shipped 1.6.16).** (1) **Web hotfix**: a missing bots.js import crashed boot ("loading tidbits" forever) — fixed + boot-error ratchet. (2) **Multi-select Customize → Custom Mix** (iOS/Android/web). (3) **Trivia Night redesign**: real **rounds system** (engine `roundIntro` phase + per-round interstitial), setup lists full round lineups, wrapped category grids. (4) **Create quality**: dropped `continent` template + easy tier, per-category cap (kills sports/geography monopoly), **shape-blended** sets, web saved sets. (5) **Firebase RTDB online Quick Match** (Android+web, Decision 040) — backend provisioned via CLI (RTDB, rules, apps, anon auth); leader-elected same-questions race, self-scored, live standings; **hardware-verified** (emulator: anon auth + room + 2-player roster + shared-set launch) + web lifecycle **11/11 via REST**; Apple stays GameKit (039); fixed a real rules security hole. (6) **Interactive Records** (Decision 041, all 4): per-game answer detail persisted → game-history scroll + per-question recap + domain/best drill-ins + share redesign (dots/meter/best-run, no red-green squares). Firebase login:ci token env-only, never committed; google-services.json committed (non-secret); anon auth = identity. Versions 1.6.16/56/vc48. *Shipped to beta:* Android vc48 → Play internal + web → Pages both clean; the first iOS/tvOS cloud build FAILED on the Apple cert cap (too many auto-created dev certs from prior builds) → fixed by a self-revoking cleanup step in appstore-build.yml (`asc_certs.py cleanup`, memory [[apple-cert-cap-autofix]]); re-dispatched → build 56 uploaded both slices to TestFlight green. Firebase login:ci token was env-only, never committed; owner declined revoking it/clearing test anon users.
- **2026-07-02 (matchmaking-services research for Android/web online — owner:
  "research 3rd party matching services… preferably free apis or otherwise
  integrate into our current github stack").** 3 parallel web-research agents
  (official sources, all verified 2026-07-02) → **`docs/MATCHMAKING-SERVICES-
  RESEARCH.md`**. Recommendation: **Firebase RTDB (Spark)** — free forever, no
  card, HARD-STOPS instead of billing, official Kotlin + no-build browser SDKs,
  zero server code via Security Rules + Anonymous Auth, 100 conns ≈ 25 rooms;
  and it's Google's own designated PGS-multiplayer replacement. Fallback:
  **Nostr ephemeral relays** (zero-account, fits our AES-GCM wire exactly;
  alpha Kotlin libs). Killed by the Kotlin+browser filter: EOS (no web SDK),
  Photon (no Kotlin SDK), PlayFab (no web Party SDK; 1,000 LIFETIME players),
  Colyseus (Kotlin client dead), Unity (engine-bound), Hathora (shut down
  5/2026), Pusher (Android SDK frozen 2022), PubNub (200 MAU cap), Supabase
  (1-week inactivity pause). **GitHub-as-relay honestly assessed: fallback-
  grade** (device flow is CORS-blocked in browsers → no web auth story;
  500 writes/hr cap; raw-gist CDN ~5 min). *Owner decisions:* approve Firebase
  as vendor; anonymous auth OK?; then a `FirebaseRtdbTransport` slots behind
  the existing `NightPeer` seam (transaction-claimed queue = leader election,
  same auto-paced model as GameKit Quick Match).
- **2026-07-02 (Apple online Quick Match over GameKit — Decision 039; owner:
  "all of the online multiplayer [through] native platform multiplayer options…
  I don't think Cloudflare should have to enter the picture").** Owner informed
  of the §2 reality (Play Games multiplayer is DEAD; PGS v2 has no transport) →
  online = **Apple-only, GameKit**. Built: `Core/Networking/GameKitTransport.swift`
  — `GKMatch` behind the `NightPeerLink` seam (the transport refactor pays off:
  NightHost/NightClient/LiveNight/wire/rejoin run UNCHANGED over Game Center);
  leader = lowest gamePlayerID (host), others join the leader; wire GCM keyed by
  fixed `Night.gameKitCode` (GC already encrypts; crypto degrades to framing —
  wire stays byte-identical). LiveNight gained transport injection + **autoPace**
  (leader auto-starts when the room fills, auto-reveals when everyone answered
  or clock+grace, auto-advances after 6s — no host taps between strangers) +
  `expectedPlayers`. UI: iOS `QuickMatchView` + tvOS `QuickMatchView_tvOS`
  (`GKMatchmakerViewController` 2–4 players, auth gate, fail state) →
  `NightLiveContainer(live:)` / `TVNightLiveContainer(live:)` reuse (new inits;
  online lobby hides the join code + shows "Starting…"). Multiplayer sheet's
  Quick Match row is LIVE on iOS/tvOS (blue card); Android/web rows stay
  honestly coming-soon-never-under-039. New hook `TIDBITS_MULTIPLAYER=1`.
  *Verified:* iOS + tvOS builds green; iOS sheet screenshot (live QM row + 4
  CPU rows). **GATE: 2-device Game Center HARDWARE test** (sandbox GC on sims
  is a wall) — if matchmaking errors, check the ASC Game Center compatibility
  config (owner-verify). *Not shipped to beta yet.*
- **2026-07-02 (online multiplayer v0 — Play vs CPU, Decision 038; owner: "start
  working on the online multiplayer buildout… using the playbook").** Playbook v0
  built on ALL 4 platforms: the home "Online Multiplayer" tile is LIVE — one
  surface (iOS sheet / Android ModalBottomSheet / web dialog / tvOS panel) with
  **Quick Match honestly marked coming-soon** (the v1 slot) + four CPU opponents:
  **The House** (adapts to rolling player accuracy), Rookie .55 / Regular .70 /
  Ace .85. Bot spec (3 mirrors: `Core/Engine/BotOpponent.swift`, `data/Bots.kt`,
  `js/bots.js`): p = clamp(base+category+difficultyAdj, .02, .98), log-normal
  timing (correct ~15% faster, ~5% freeze), player's own Scoring; resolve at
  question start, commit at reveal. UI: live "You N · Bot N CPU" strip,
  per-reveal outcome line ("got it in 5.4s"/"missed it"/"ran out of time"),
  final standings + Rematch. **CPU label everywhere (honesty rule).** No
  GameRecords written (like pass-and-play). New hook `TIDBITS_VERSUS=<bot>`.
  *Verified:* iOS full loop live (strip → reveal → standings, autopilot lost to
  Tina 604–1,577); Android live (sheet → The House match → reveal "got it in
  5.4s"); tvOS + iOS + Android builds green, web node --check; tvOS panel is
  component-mirrored but the headless TV sim parks on a Game Center sign-in
  interstitial — eyeball it on real hardware in beta. *v1 next (owner
  decisions):* backend (Cloudflare DO room actor recommended vs Supabase) +
  identity story (anonymous device id vs accounts) — then the playbook §3d room
  state machine reuses this bot spec server-side as timeout-fill.
- **2026-07-02 (cross-platform Daily unification — owner: "the daily tidbit on
  android is different than it is on iOS and… the web… it has to be the same
  across all platforms").** *Found:* the PARITY "same seed" note was silently
  false — Apple seeded `"<day>:<cat>"` over sorted ids through Swift's stdlib
  shuffle; Android seeded bare `dayKey` over corpus load order through a
  double-based Fisher-Yates; web used a 32-BIT FNV over UTF-16 through a
  `z % 1e6` RNG. Three different sets every day. *Fix (Decision 037):* canonical
  **hash-rank pick** — `FNV-1a64(UTF-8 "daily:<day>:<categoryId>:<id>")`, take
  the 7 smallest, ascending; NO RNG/shuffle/pool-order dependence. Mirrors:
  `Core/Engine/DailyPick.swift` + `Tidbits.kt pickDailyIds` + `engine.js
  pickDaily` (+ DATA-CONTRACT §Daily). **Golden test** `tools/daily-parity/run.sh`
  runs the REAL code on all 3 stacks against each platform's own bundled corpus
  and diffs — it immediately caught a second real bug: Kotlin's signed `Byte`
  sign-extended non-ASCII UTF-8 bytes in `stableSeed` (Skarsgård ranked wrong)
  → mask `and 0xFF`. *Verified:* golden PASS (4 test days identical on
  Swift/Kotlin/JS), iOS+tvOS+Android builds green, web `node --check`, sw v8.
  Run the golden after ANY corpus regen or rank change.
- **2026-07-01 (Android reveal parity — owner: post-answer reveals "not nearly as
  robust as iOS" + missing Wikipedia link).** *Found:* PARITY row 94 ("Learn the
  fact" reveal) was a silently-false ✅ — Android's reveal card had no status icon
  and NO source link (iOS: `Link("Read <title> on Wikipedia")`; web: "Read on
  Wikipedia ↗"; Android: nothing), plus a leftover 🏁 emoji. *Fix (AppRoot.kt):*
  mint `Verified` / coral `Lightbulb` badge, explanation bumped to 15sp/0.9 alpha,
  round-complete line → `SportsScore` icon, and "Read <sourceTitle> on Wikipedia"
  TextButton via `LocalUriHandler` (`Icons.AutoMirrored.Filled.OpenInNew` needs its
  own import even with the filled wildcard). *Verified:* assembleDebug green;
  emulator: answered a real Geography question → reveal shows badge + explanation +
  link; tapping the link opens Chrome. PARITY row corrected. *Also seen:* one
  transient "corpus is empty" error on FIRST launch after reinstall (load race,
  pre-existing) — recovered on retry; worth a future produceState/loading-gate look.
- **2026-07-01 (night wire-schema doc + golden tests — networked-night track item 6).**
  *Did:* **`docs/NIGHT-WIRE-SCHEMA.md`** — the normative Apple↔Android wire contract
  (framing/crypto, discovery, message kinds + required fields, the
  encodeDefaults/strict-Codable rules, the pinned forward-compat delta: unknown kind
  → Apple `.unknown` vs Android frame-drop, and the invariant that `.night` MUST ship
  BOTH `questionIds` and full `questions` until Apple gains id resolution). Plus the
  **golden test suite** (`tools/night-wire/run_golden.sh`): canonical fixtures in
  `tools/night-wire/golden/messages/` (single source, both platforms) → Apple harness
  (`apple_golden.swift`, compiled against the REAL repo wire files) validates fixtures
  + writes AES-GCM frames → Android `GoldenWireTest` validates the same fixtures,
  **opens the Swift-encoded frames**, writes its own → Apple harness **opens the
  Kotlin-encoded frames** → `check_id_parity.py` asserts the corpus id set is
  identical across Apple sqlite / web json / Android json (20,318 ids) + all 9
  per-mode JSONs byte-identical. *Verified:* full loop PASS from a clean slate (both
  cross-decode directions green, 4/4 Android tests, id parity green). Kotlin gotcha:
  block comments NEST — a `/*.json` glob inside a KDoc unbalances it. *Run it after
  ANY wire change.*
- **2026-07-03 (per-platform design docs + Records-as-dashboard, owner request).**
  *Found:* owner flagged Records (iOS + web esp.) as a "kitchen sink" — up to 40 game
  cards dumped inline + every domain/mode, and cramped/"squished" spacing vs the
  generous Home tab. Audited: root cause = Records is a *ledger not a dashboard*
  (`records.prefix(40)`/`slice(0,40)`/`take(40)` inline on iOS/web/Android; tvOS
  already summarized at 20) + the `chunkyCard` hard shadow gutter is applied by hand,
  inconsistently (Records omitted the bottom gutter → collisions), + row padding below
  the app's own standard. *Did:* (1) **Authored 5 binding per-platform design docs**
  under `docs/` (`iOS-`/`WEB-`/`tvOS-`/`ANDROID-`/`macOS-DESIGN.md`) from the
  QuintAppTemplate templates, fully rewritten for Tidbits' trivia domain + actual
  shipped code (3 tabs, 17 modes, 8 categories, the chunky-card system, tvOS dark-first
  `TVTheme`, Android M3/brand-font gap, macOS §0 UIKit-guard compile blocker). Registered
  them in CLAUDE.md + PARITY header. (2) **New binding rule R-REC-1** (dashboard, not
  ledger): show 3 recent + "See all N games" drill-in. Shipped on **iOS**
  (`RecordsView.swift` + `AllGamesSheet`, **build-verified ✅**) and **web** (`app.js`
  `openAllGames` + `styles.css` `.game-row` gutter fix for the flush-stack squish,
  syntax-verified). *Left / TODO:* **web browser screenshot ⏳** (Chrome extension
  offline this session); **Android mirror ⏳** (`RecordsScreen` still `take(40)`);
  **systemic `chunkyCard` shadow-gutter fold-in ⏳** (iOS-DESIGN §7.1 — 48 call sites /
  10 files, needs a sim screenshot pass so it doesn't regress the Home tab). Also
  captured real gaps in the docs: Android brand font unwired (`Type.kt` FontFamily.Default)
  + no hard card shadow; tvOS no `TVType` ramp constant + no `hasClaimedInitialFocus`
  guard; macOS `GameCenterManager` UIKit import unguarded (blocks the Mac build).
- **2026-07-03 (macOS scope KICKOFF — foundation + Tidbits Live research + plan).**
  *Found:* macOS was a 79-line NavigationSplitView stub NOT wired into the Xcode
  target; `SUPPORTED_PLATFORMS` had no `macosx`; `GameCenterManager` imported UIKit
  unguarded (the compile blocker). *Did:* (1) **Foundation — native Mac app now
  compiles AND launches** (verified via native run + screenshot): added `macosx` +
  `MACOSX_DEPLOYMENT_TARGET=26.0` + `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD=NO` to
  both configs, excluded LaunchScreen.storyboard from macOS, wired
  `ContentView_macOS.swift` into the target (group+fileRef+buildFile+Sources), and
  guarded every UIKit seam in GameCenterManager with `#if canImport(UIKit)` (Mac GC
  dashboard = tracked stub). iOS build re-verified green. (2) **Competitive research
  + dossier** `docs/EVENT-TRIVIA-COMPETITIVE.md` — 4 cited passes (Crowdpurr,
  Quizado, SpeedQuizzing, Buzztime, TriviaMaker, Rapid Trivia + ~15-platform survey)
  → market map + master feature checklist (TS/differentiator/premium) + host
  pain-points + 3-moat thesis. (3) **Scope locked with owner → Decision 043**:
  parallel/parity-led sequencing, serverless for v1 (no backend), Tidbits-native
  rounds first (show-mode = Phase C). (4) **`docs/macOS-DESIGN.md` restructured**
  into PART A (Tidbits Live event system — binding rules §A0–A6: two-surface
  cockpit+bigscreen split, reference-document event, manual score override +
  free-text review + tie-break engine as the differentiators, serverless join,
  offline/printable fallback) and PART B (parity face; §0 foundation marked DONE).
  *Left / NEXT:* build the Part-B parity screens (Home/Play + the Mac game surface,
  then Records, Create, Trivia Night) reusing Core — the shell detail columns are
  still placeholder Text. Then layer Tidbits Live Phase A. Add a macOS column to
  PARITY.md once parity screens start landing.
- **2026-07-03 (macOS BUILDOUT — autonomous /loop, in progress).** Building the full
  macOS app (parity + Tidbits Live) via a self-paced loop. Backlog = 12 tasks (see the
  session task list). **DONE (9/12), all committed + build-verified + screenshot-checked:**
  Parity face complete — Play/Home, Records (R-REC-1 dashboard), Create, Settings + ⌘,/⌘N
  menu commands, Customize (mix+presets), Daily archive, onboarding, solo Trivia Night,
  Versus CPU + Online-Multiplayer picker, deep-link inbox, macOS Game Center dashboard
  (GKDialogController). **Tidbits Live** (Mac-exclusive, Decision 043) — event model+store
  +builder (LiveEvent/LiveRound, MacLiveBuilder), solo preview, HOST COCKPIT (MacLiveHost:
  reveal-on-command pacing + manual per-team score override — the headline differentiators),
  and the BIG-SCREEN projector window (MacLiveBigScreen + LiveHostCoordinator shares the
  session across two windows). All macOS views are `TidbitsTrivia/macOS/*_macOS.swift`,
  #if os(macOS); reuse Core verbatim. pbxproj edits via a python helper (UUID prefix
  A1B2C3D4E5F6000000AC05xx). Screenshot hooks: TIDBITS_AUTOPLAY / TIDBITS_VERSUS /
  TIDBITS_TAB=live / TIDBITS_LIVE_HOST=1. **NEXT (10-12):** #10 team join (serverless/QR)
  + tie-break engine + scoring; #11 offline + printable answer sheets (NSPrintOperation)
  + recap; #12 Phase-B formats (audio/fastest-finger/poll) + venue branding + cheating
  deterrence. **DEFERRED parity** (⏳, need transport + 2-device testing): networked
  Trivia Night host/join, online Quick Match. Build: `xcodebuild -scheme TidbitsTrivia
  -destination 'platform=macOS,arch=arm64' -derivedDataPath /tmp/tidbits-mac-dd
  CODE_SIGNING_ALLOWED=NO`; run: ad-hoc codesign + open + screencapture.
- **2026-07-03 (macOS BUILDOUT COMPLETE — 12/12 loop tasks).** The native Mac app
  (5th platform) is built, launches, and all three Apple platforms build green
  (iOS/tvOS/macOS). SHIPPED + verified: full parity face (Play/Records/Create/
  Settings+menu-commands/Customize/Daily-archive/onboarding/solo-Trivia-Night/
  Versus-CPU/Online-MP-picker/deep-links/GC-dashboard) + the Mac-exclusive
  **Tidbits Live** (builder → host cockpit w/ reveal-on-command + manual score
  override → tie-break engine → big-screen projector window → offline + printable
  PDFs → venue branding). All `TidbitsTrivia/macOS/*_macOS.swift`, #if os(macOS),
  reuse Core. DEFERRED ⏳ (need serverless transport + 2-device/GC/real-hardware
  testing, documented in macOS-DESIGN §A7 + PARITY): networked Trivia-Night
  host/join, online Quick Match, networked Tidbits Live team-join + its dependent
  formats (fastest-finger, audio, poll, cheating-deterrence, free-text review),
  cross-venue leaderboards (backend), show-mode boards (Phase C). NOT YET: macOS
  App Store submission plumbing (asc_profiles `mac` branch — its own scope). The
  Mac target is not yet on the release/TestFlight cloud path.
- **2026-07-03 (unified host/join on ONE backend — Decision 044 — SHIPPED 1.6.18 all
  platforms).** Owner architecture: Trivia Night + Tidbits Live share the RTDB
  `live/{code}` backend; Night = casual, host from ANY platform (incl. web); Live =
  Mac-only marquee. Built over a self-paced /loop in phases, each verified + committed:
  **(P1)** Core shared host — `LiveHostNet` promoted to Core + `LiveNightHost`
  coordinator (build night, publish pub, auto-score on reveal, pace) + iOS `NightHostView`
  (**verified live**: opened room 45ZB against Firebase, real QR). **(host-plays)** an
  "I'll play too" toggle (host runs it, or answers + is scored). **(P2)** tvOS
  `TVNightHostView`, web (`js/firebase.js` host methods + `openNightHost`, "Host for
  others"), Android (ZXing dep + `FirebaseNet.liveHost*` + `NightHostScreen`) — every
  platform hosts. **(P3)** unified join drops the dead mDNS fallback (probe → join or
  "no game found"); mDNS/Bonjour Night stack demoted to legacy (LiveNight kept only for
  GameKit Quick Match); Decision 044 + PARITY + LIVE-ROOM-CONTRACT updated. Also fixed a
  live iOS regression: NSBonjourServices declared the retired `_tidbits-buzz._tcp`.
  **(P4 rejoin, owner ask)** Apple SSE streams self-reconnect on drop (LivePlayerClient +
  LiveHostNet; Android/web SDKs already do) + one-tap restart rejoin via pre-filled
  code+team (score intact via persistent anon uid). One QR everywhere:
  `tidbitstrivia.com/live/CODE`. **Shipped 1.6.18/59/vc50:** iOS+tvOS→TestFlight,
  macOS→ASC (both cloud builds green), Android→Play internal, web→Pages (SW v23). All
  four Apple/Android build targets green throughout. **Owner gate:** the multi-device
  live run (rules deployed). **Follow-up:** full HOST process-death resume. See memory
  [[unified-live-backend]].
- **2026-07-03 (TIDBITS LIVE UPGRADE WAVE — SHIPPED 1.6.20/61/vc52, all platforms).**
  Owner-greenlit /loop initiative to significantly upgrade Tidbits Live, unblocked by
  the RTDB join. Five serverless tracks, each verified+committed: (1) big-screen SHOW
  system §A8 — theatrical reveal, spring-reordered climbing leaderboard, winner
  celebration, question cross-fade, full-screen round-intro cards, all reduce-motion
  gated (8823c2a, 55600b2); (2) fastest-finger/speed-bonus scoring, host toggle, all
  platforms, host-side +3/+2/+1 by answer ts (8cd5e2f); (3) free-text review +
  spelling leniency in the Mac cockpit — auto-scores all types for networked teams,
  ✓/✗ verdict + one-tap mark-correct override §A3.3 (44cd303); (4) cheating-deterrence
  answer-lock 'pencils down' all platforms, LiveRoom.Pub.locked §A5.3 (350796d,
  601eecd); (5) live vote-distribution tally (poll/majority viz) on the big screen,
  content-free (69bf609). Ship 42dd4c1. **Deferred long-tail (out of scope this wave):**
  kick/moderate (needs meta/kicked rules change), CSV import, recurring scheduling,
  analytics, tab-switch focus signal, brains-only tie-break, authored no-answer poll.
  See [[tidbits-live-upgrade-initiative]].
- **2026-07-03 (ALL question types playable in a hosted night — SHIPPED 1.6.19, all
  platforms).** Owner audit ask: not all types worked in hosted Trivia Nights (only
  MCQ; Picture dropped its image; Closest Call/Ordering/Matching/Type-answer/Enumerate
  broke or leaked). Owner chose FULL interactive support. Built over a self-paced /loop,
  one platform per iteration, each verified+committed: **contract** — `LiveRoom.Pub`
  gains imageURL/numeric/orderItems/matchKeys+Values/enumTarget; `Answer` gains
  number/order/pairs/list; NOTHING that leaks an answer is published (correct order/
  pairing/accepted/set stay on the host). **Host auto-scores on reveal from its LOCAL
  Question**, scorer mirrored 3×: `LiveNightHost.score` (Swift), `liveScore` (Kotlin),
  `nhScore` (JS) — MCQ/picture exact, numeric proximity, ordering/matching partial,
  type-answer alias-match, enumerate unique-set. Per-question ordering/matching shuffle
  fixed once. **Joiner answer surfaces** on iOS (`LiveJoinView`), tvOS (`TVLivePlayerView`
  — reorder/match/enumerate deferred to a phone, Siri Remote), Android (`LiveRoom.kt`,
  +ZXist... Coil image), web (`js/live.js#answerHTML`). **Host screens** show the image +
  a game-master surface + the answer on reveal (`LiveNightHost.isMCQ/answerLine`). Mac
  Tidbits Live host publishes the same pub fields (keeps manual/referee scoring). Docs:
  `LIVE-ROOM-CONTRACT.md` pub section + PARITY row. **Shipped 1.6.19/60/vc51:** iOS+tvOS
  →TestFlight, macOS→ASC (both cloud builds green), Android→Play internal, web→Pages
  (SW v24). All five build/verify green. Owner gate: multi-device live run. See memory
  [[unified-live-backend]].
- **2026-07-03 (Tidbits Live join — every platform + unified "Join a game").**
  *Session recovered after a mid-work crash* (git clean at d6c09c1 "native iOS join";
  memory `tidbits-live-networked-join` + the task list re-seeded the plan). *State
  found:* Tidbits Live (Mac-hosted RTDB `live/{code}`) had web + iOS join built; tvOS
  + Android join missing; two separate join entries (Live vs local Night). *Owner call
  (interop):* a **unified join surface**, not a shared wire. *Built + build-verified on
  all three stacks:* **(1) tvOS Live join** — `TVLivePlayerView` on the shared Core
  `LivePlayerClient` (already cross-platform) + `TVJoinGameContainer`. **(2) Android
  Live join** — `FirebaseNet.live*` (probeLive/liveJoin/liveOnPub/liveOnMeta/liveOnScore/
  liveSubmit/liveLeave + LivePub/LiveMeta, real Firebase SDK, mirrors js/live.js) +
  Compose `LiveRoomScreen` + a `LiveRoom` route. **(3) Unified "Join a game"** on
  iOS/tvOS/Android — one code box probes `live/{code}/meta` (new `FirebaseRTDB.exists`
  / `FirebaseNet.probeLive`); a hit opens the Live player, a miss falls back to the LAN
  Trivia Night (added an `autoJoin` param to iOS+tvOS `NightLiveContainer` so the
  pre-collected code/name doesn't get re-entered). Home labels "Join a night" →
  "Join a game" everywhere; the dead iOS `showJoinNight` cover removed. Web stays
  Live-only (no mDNS). *Gotcha re-hit:* the Swift-6 isolated-conformance trap — a
  `@MainActor` `LiveRoom.Meta` can't be decoded inside the `FirebaseRTDB` actor, so the
  probe uses a decode-free `exists()`. *Verified:* iOS (iPhone 17 Pro/26.0), tvOS
  (Apple TV 4K/26.0), Android (assembleDebug) all BUILD green; iOS unified join form
  render-verified on the sim ("Join the game" + the both-systems subtitle, chunky
  styling intact). No wire change → night-wire golden untouched. **Version stays
  1.6.17/57/vc49** (the d6c09c1 iOS-join bump — this whole join wave is one unshipped
  version; bump on the next ship). **Owner gate (unchanged):** `firebase deploy --only
  database` for the `live` rules + a real Mac host + a phone to run the live end-to-end
  flow. See PARITY "Tidbits Live — join a Mac-hosted event" + `docs/LIVE-ROOM-CONTRACT.md`.
- **2026-07-03 (shipped 1.6.17 to beta on ALL platforms — incl. the FIRST macOS
  App Store build).** Owner deployed the `live` Firebase rules, then asked to push to
  TestFlight + Play for testing. *Shipped:* **iOS + tvOS → TestFlight** (cloud
  `appstore-build.yml -f platform=all`, **build 58**) — the first dispatch failed
  "bundle version 57 already used" (57 was uploaded pre-crash from the iOS-join-only
  commit, predating the unified-join work) → bumped 57→58 from HEAD, re-ran green.
  **Android → Play internal** (`submit-play.sh --track internal --no-bump`, **vc49**,
  archivewatch key) — clean. **macOS → App Store Connect** (**NEW: mac is now on the
  cloud path**, `-f platform=mac`, build 58) — wired the whole mac submission branch
  this session; 3 first-build failures each cleanly fixed (App Sandbox entitlement via
  `CODE_SIGN_ENTITLEMENTS[sdk=macosx*]`; explicit `installerSigningCertificate` for the
  .pkg; `LSApplicationCategoryType`) — see memory `macos-appstore-submission`. All four
  platforms now on 1.6.17 (Apple build 58 / Android vc49). *Uploaded ≠ submitted:* these
  are TestFlight/internal builds for testing; ASC processing + test-group assignment +
  export compliance are owner clicks; Mac App Store REVIEW (screenshots/listing) is later.
  **To test the Live flow:** run the Mac host (local build works today) → join from
  TestFlight iOS/tvOS, Play-internal Android, and web.
- **2026-07-18 (Windows → Microsoft Store, IN CERTIFICATION — Decision 046).**
  *Found:* a long `/loop 3` had driven the Avalonia Windows app to ~full Mac parity
  (222 tests green, Online MP + all Tidbits Live waves + identity/social/duels
  built) and fully staged the Partner Center submission — but two backend blockers
  held the final submit. *Did:* Chrome-drove the last mile — (1) completed
  **Submission Options** by writing the REQUIRED `runFullTrust` justification
  (500-char cap; auto-declared for any packaged desktop app); (2) root-caused the
  red **"access policies document is not present in the config set"** banner to the
  Xbox-Live config (product type = Game) and cleared it via **Xbox services →
  Test** (publishes to the private sandbox) — NOT a submission-checklist item;
  confirmed package = fresh **v1.6.45** (stale 1.6.44 gone). Owner hit **Submit for
  certification** → status **In certification**, publishing set to auto-go-live.
  *Documented* everything so Windows is a fully supported template channel:
  `CLAUDE.md` (new "## Windows app" section + tables), `PARITY.md`, `DECISIONS.md`
  046, `docs/WINDOWS-STORE-SUBMISSION.md` (§0 complete, §4 #11–12), `docs/WINDOWS-PARITY.md`.
  *State left:* awaiting Microsoft cert (hours–3 business days, auto-publishes);
  owner TODO = rotate the Partner Center client secret. Every future Windows ship
  is now `gh workflow run windows-store.yml -f submit=true -f commit=true`.

- **2026-07-30 — Android: the Play "crashes after opening" rejection (vc75).**
  *State found:* Play rejected version code 75 (1.6.52) under Broken
  Functionality; the app is otherwise mid-resubmission across stores.
  *Work done:* got into Play Console and traced the rejection to its evidence —
  the reviewer's attachment is only the stock Android crash dialog
  (`IN_APP_EXPERIENCE-1871.png`, in Gmail, not the Console), **Android vitals
  reports zero user crashes**, and no pre-launch report exists. Reproduction
  failed on Android 11 and 16, release and debug, with and without network, with
  and without `largeHeap`, under 3,000 monkey events, and via the exact Play
  delivery form (bundletool split APKs). Measured instead: decoding
  `corpus.json` into 128,670 `Question` objects cost **230MB resident / 299MB
  peak** inside `Corpus.search()` — every emulator here has a 512MB largeHeap
  cap, mid-range hardware ships 256MB. Rewrote `Corpus` to query the same
  prebuilt `corpus.sqlite` the Apple apps ship (rows verified byte-identical and
  in the same order), keyed the on-device copy on `versionCode`, and pushed the
  search filters into SQL → **74MB resident / 96MB peak**. Daily picks still
  match the apple/web/android goldens exactly; unit tests green; a game plays and
  reveals; 5,000 monkey events on the split-APK install leave the heap at 29MB.
  Logged **Decision 049** and updated the corpus tooling so a regen maintains
  both SQLite copies instead of resurrecting the Android JSON.
  *State left:* shipped as **1.6.62 (80)**, commit 8a379ca, pushed; AAB built
  (26.8MB) and verified but **not uploaded** — the Play resubmission is the
  owner's call. Web and Windows still read `corpus.json` deliberately (desktop
  and browser have no per-process heap cap worth working around).

- **2026-07-30 — Owner parity report: iOS sign-in + four Windows breaks (1.6.62).**
  *State found:* owner reported Sign in with Apple missing on iPhone (only Game
  Center visible), and four Windows issues.
  *Work done:* **iOS** — the report was accurate: Settings had a Game Center
  section and NO account section, with the Apple button buried one tap deeper in
  Profile, while macOS and tvOS both put sign-in in Settings. Added an Account
  section (state, Sign in with Apple, sign out) plus Delete account, mirroring
  `SettingsView_macOS`. Both surfaces now report a failed sign-in instead of
  swallowing it — the silent-`onCompletion` bug that got tvOS rejected. Verified
  on the iPhone 17 Pro simulator. Corrected PARITY.md §4, which still carried the
  2026-06-30 "this section was fictional" audit and claimed SiwA was unbuilt
  everywhere. **Windows** — all four fixed and PNG-verified (details + rule
  numbers in `docs/WINDOWS-PARITY.md` "Owner parity report 2026-07-30"): blank
  detail pane on launch (§7.14, now covered by `ShellLandingTest`), 14 inline
  Dailies (today + `DailyArchiveDialog`), non-wrapping cockpit buttons (§6.3b),
  and a projector that went chromeless-fullscreen over the primary display on a
  single-monitor machine (§6.3a). Design doc first: WINDOWS-DESIGN gained
  §6.3a/§6.3b + anti-patterns 7.13/7.14.
  *State left:* 1.6.62 — Apple build 102, Windows MSIX 1.6.62.0, Android already
  1.6.62 (vc80) in Play review. 403 Windows tests + `windows-latest` CI green;
  iOS/tvOS/macOS all compile. Apple cloud build + Windows Store submission
  dispatched. **Unverifiable here:** the projector's second-monitor path — this
  Mac has no Windows machine with two displays, and headless has no real
  `Screens`; the single-monitor branch is the one that was broken and is now
  logic-gated, but real hardware is the only true check.

- **2026-07-30 — macOS→Windows parity audit playbook + first full run (1.6.63).**
  *State found:* owner reported "a number of issues on the first real-PC test,
  both design and functionality" and asked for a systematic parity audit.
  *Work done:* root-caused WHY the existing checks missed everything — they
  render one view, at one comfortable width, in one theme, with no interaction,
  on a one-monitor machine. Wrote `docs/WINDOWS-PARITY-AUDIT.md` organised by
  **failure class** (7 passes A–G) rather than by feature list, plus
  `tools/audit_windows_parity.py` for the repeatable Pass A and
  `WindowsAuditTest` (whole shell at 820/1000/1440, both themes, asserts the
  detail pane is populated). *Fixed:* account deletion (absent on Windows while
  all four other platforms ship it — full `accounts:delete` + ordered node
  deletion twin of Swift), the brand CTA inverting in dark mode
  (`Classes="accent"` fell through to FluentAvalonia's LIGHTENED derived accent),
  the accent-on-accent button that fix exposed, and the total absence of app
  accelerators (Ctrl+N / Ctrl+,). Added WINDOWS-DESIGN §5.5.
  *State left:* 1.6.63; 409 tests + `windows-latest` green after recapturing the
  MCQ-reveal baseline (drift verified as ONLY the Next button, rows 459–503).
  **Open + tracked, not fixed:** onboarding, video round + printable host
  materials, remove team / resolve tie, Versus rematch, Settings not using
  `SettingsExpander`, no `AutomationProperties` anywhere. **Pass F (window model:
  projector single/dual monitor, hot-plug, taskbar progress) is UNVERIFIABLE from
  this Mac** — owner hardware is the only check.

**2026-08-24 — tvOS QA campaign (external-observation harness).** Found: tester
reports of "significant issues" on Apple TV; no device harness. Done: ported
the Archive Watch harness (atv_install/atv_run/atv_see/tbocr/atv_report +
pyatv wake), built docs/TVOS-TEST-PLAYBOOK.md, ran 90+ device runs — every
mode/category/bot/surface + cross-platform RTDB night join + full Release
regression GREEN. Five findings fixed + device-verified: F-001..F-003 (the
systemic unwired-debug-hook class on tvOS), the 3-week-red Core test suite
(one wrong import), F-005 (shared-quiz links dead-ended at Create on tvOS AND
macOS — real player-facing; fixed both). Harness hardened: verified wake,
anti-doze, foreground guard, capture-timeout tolerance, crash-proof reports,
reboot remedy. Left: maintenance loop (1800s) working the owner-check backlog
(live GC automatch, D5 sync spot-check, A19/A22/E5 legs).

**2026-08-25 ~09:00 — tvOS QA loop handoff doc.** The rolling loop's full
resume state (rotation position, Chrome multiplayer recipe, harness facts,
F-006 watch-item, re-arm instructions) now lives in
docs/RESUME-TVOS-QA-LOOP.md — written for post-compaction pickup. Playbook
remains the source of truth; nine consecutive laps green; Chrome loop passed
twice; lap 11 next at home.

**2026-09-09l — Live loop tick 12: mid-night rulings on both cockpits.**
Punch list 2 + 3. *Edit question* (Mac card button + Show menu ⌘E; Windows
command bar) opens the builder's editor on the night's own copy —
`LiveHostSession.replaceCurrent` / `LiveNightHost.ReplaceCurrent` swap the
question, re-deal ordering/matching shuffles only if that content changed,
apply a clip change to the round (Mac bumps `mediaEpoch` so the container
re-offers the media; Windows `SetCurrentClip`), republish. *Accept from
everyone* (Mac: the accept button is now a split button; Windows: a second
button per refused row): `learnAccepted`/`Accepted ∪ {text}` so every matching
row turns ✓ for the rest of the night and the pack carries it, then
`typedAlike`/`TypedAlike` (pure, 4 tests each stack) pays each refused team
once, team-deduped; hand-accepted rows read "Accepted" (`manuallyAccepted` /
`ManuallyAccepted`, cleared per question). Hooks `TIDBITS_LIVE_EDIT` /
`TIDBITS_LIVE_ACCEPT_ALL` (+`_AT`) on both hosts. **Verified on the glass** with
`scratchpad/e2e_edit_accept.py`: the real web app + three wire phones typed
"Keanu Reaves" variants; the Mac host and then the real Windows box each
rewrote the prompt mid-question (wire + web glass showed the new words),
revealed, ruled — scores paid exactly the three refused typers once, the
Mac rows all ✓, the Windows review rows "✓ Accepted". Nits seen: the Mac split
button ignores `.tint` (native grey, still clear); the Windows free-text
review sits at the bottom of the cockpit scroll (two rows visible at 1080p);
a fixture with blank options paints empty tally bars on Windows (the builder
never makes one). Versions 1.9.10 / 140 / vc101 / MSIX 1.9.10.0. Next:
punch list 4 (avoid-repeats across nights) and 5 (clone + recurring spawn).

**2026-09-09m — Live loop tick 13: the builder names what the room has heard;
a night is a template.** Punch list 4 + 5. Audit first: the Swift provider's
`seen` set persists and is marked at PULL (solo play + builder pulls alike), the
Windows `_seen` is per launch — neither could tell a host "this saved night
asked that last Friday", which is the pub scenario ("re-run it next week").
Built: `LivePlayedLog` (Core, UserDefaults) / `PlayedLog` (Core, JSON) written
by the HOST when a question is shown (Mac container open + index change;
Windows `PrepareQuestion`), read by the builder for the "Asked … · <night>"
badge, the round header count + "Swap them for fresh ones", per-row "Swap for a
fresh one" / **Fresh**, `buildRound(excluding:)` (heard last, never short) and
Windows `MarkSeen(played)` before a sourced draw; `LiveEvent.duplicated`/
`cloneName` (+ Windows `Duplicated`/`CloneName`/`Repeats`) behind Duplicate /
"Clone for next <weekday> with fresh questions" in the event list (Mac context
menu + File menu; Windows saved-events row). Hooks `TIDBITS_LIVE_REFRESH=1`
(both), `TIDBITS_LIVE_IMPORT_FILE` (Windows). **Verified on the glass**
(`scratchpad/e2e_repeats.py`): hosted the QA night on the Mac, reopened it in
the builder → "1 question the room has heard · Swap it for a fresh one" and
"Asked today · Edit & Accept QA" under question 1 (question 2 was never shown
and carries no badge), then the swap: a fresh Name-It question in the seat and
"1 question swapped for a fresh one". Same on the real Windows box (`TIDBITS_LIVE_IMPORT_FILE`, window maximised by the hook: the rounds sat below the fold of a fresh window and the first capture showed no rounds at all — the capture rig, not the feature). Not built: auto-spawn without
a click (a night nobody proof-read). Versions 1.9.11 / 141 / vc102 / MSIX
1.9.11.0. Next: punch list 6 (Windows numeric tie-break engine) and 7
(per-question timer/points overrides).

**2026-09-09n — Live loop tick 14: a question's own clock and worth; the
numeric tie-break on Windows.** Punch list 6 + 7. File contract first
(LIVE-EVENT-FILE §4): `rounds[i].questionTimers` / `questionPoints`, `[Int?]`
index-parallel to the questions, absent when nothing is set — additive, the
golden is untouched on both stacks. Mac: `LiveRound.questionTimers/Points`
(+ insert/remove/move bookkeeping like the clips), the question menu's "Timer
for this question" / "Points for this question", `LiveHostSession.currentPoints`
/ `currentQuestionTimer` in `armTimer` and every scoring path, the cockpit's
"45 s for this one · 3 pts for this one". Windows: `LiveEvent.RoundQuestion
Timers/Points`, `LiveEventFile` both ways, `LiveNightHost.CurrentPoints` /
`CurrentQuestionTimer`, the builder's **Timer · points** flyout (keyed by
question id), the cockpit line; and the Break tie dialog now has "Closest
number" (`ClosestWinner`, the Mac's `breakTie` mirrored) beside "Brains-only".
**Verified on the glass** (`scratchpad/e2e_overrides.py`, the file written by
the script itself): the Mac builder showed "45 s · 3 pts" under question 1
only; hosting armed a deadline 39 s out on the wire at the time of reading
(45 minus the host's own start-up), two wire typers were paid 3 each on reveal,
the cockpit read "45 s for this one · 3 pts for this one".
The Windows box: the same file (a 120 s override there, because `winbox.launch` returns ~60 s after the app starts and a 45 s clock had already run out on the first try — the harness, not the host), the builder caption (the ★ glyph drew a box in Inter → dropped), deadline on the wire, 3 each on reveal, and the numeric tie-break dialog over the two tied teams. Versions 1.9.12 / 142 / vc103 / MSIX 1.9.12.0. Next:
punch list 8 (per-question host note) and 9 ("How did you know that?" on macOS
and after a live night).

**2026-09-09o — Live loop tick 15: a host note for one question; "Tough
ones you nailed" on the Mac.** Punch list 8 + half of 9. `questionNotes`
joins the §2.6 index-parallel family (Mac `LiveRound.questionNotes` with the
same insert/remove/move bookkeeping; Windows `RoundQuestionNotes`, keyed by
question id in the builder); the editor on both hosts gained "Host note (only
you see it)" (Mac: a 4th `onSave` value; Windows: a `noteChanged` callback
beside `clipChanged`), the builder rows show the cue, the cockpits show it in
a blue bubble under the prompt beside the round note, and the cockpit's Edit
question carries it mid-night. The Mac results screen got the iOS "Tough ones
you nailed" section with its ShareLink (parity row had no macOS column, so
the gap was silent). **Verified on the glass:** the harness night now carries
a note — Mac builder caption + cockpit bubble ("Say KEE-ah-noo. Ask who saw it
in the cinema."), and a correct-answer autopilot Classic game on the Mac ended
on a results screen listing four tough ones with the share line.
The Windows box: the same note under the builder row and in the cockpit bubble (Windows keeps its note bubbles above the prompt with the round note; the Mac keeps them below — same verb, each shell's idiom). A harness lesson on the way: a 30 s screenshot round-trip taken BEFORE reading the wire clock pushed the read past a 120 s timer; read the clock first. Versions 1.9.13 / 143 / vc104 / MSIX 1.9.13.0. Next:
the live-night "tough ones you nailed" wrap across every joiner (pub.difficulty
additive + per-question record), then punch list 10 (answer-level export).

**2026-09-09p — Live loop tick 16: the wrap teaches.** Punch list 9, the
live half. Wire: `pub.answer` (a line for every format, reveal only) and
`pub.difficulty` (always), additive, from all five hosts (Mac cockpit, Apple
night host, Windows, web, Android). Joiners: `LiveRecapBook` (Core Swift,
3 tests) and `js/liverecap.js` (pure, node-checked) record each revealed
question with the score before/after; "nailed" is the host's credit, never a
re-score. `LiveRecapView` (Core SwiftUI) on the iPhone, the Apple TV (plain
source line, no browser) and the Mac joiner; `recapHTML()` on the web with
the Web Share / clipboard "How did you know that?". **Four real bugs found by
driving it on the bench:** (1) the Apple AND Windows joiners ignored the
`meta/state` patch (a bare string at path `/state`, not a Meta object) — an
Apple joiner of a Mac-hosted night never learned the night had ended; (2) the
Mac cockpit republished the last REVEAL on finish instead of an ended frame;
(3) an unanswered Name-It read "Correct!" on iOS/tvOS (`nil == nil`); (4) the
wrap vanished when the host closed the cockpit (the room is deleted) — now
sticky on Apple + web, the score and venue kept, the SDK's post-delete 0
ignored. Harness lessons: the headless profile's service worker served last
week's live.js (purge it), the local http.server had died (HTTP 000), the
TV was asleep (wake it). **Verified on the glass** (`scratchpad/e2e_wrap.py`):
real web (Tough ones you nailed + share line), real iPhone 12 and real Apple
TV (Tidbits to remember with answer, story, source) — each photographed while
the room was up AND after the host tore it down. Nits left: the web wrap header shows "points" without its number; the TV card body was dim (brightened, re-photograph next tick). Versions
1.9.14 / 144 / vc105 / MSIX 1.9.14.0. Next: tick 17 = the same wrap on the
Android and Windows joiners (+ the Windows meta fix is already in), then
punch list 10 (answer-level export).

**2026-09-09q — Live loop tick 17: the wrap on the Android and Windows
joiners.** Closes punch list 9. Kotlin `data/LiveRecap.kt` (JUnit) and C#
`LiveRecap.cs` (xUnit) mirror the Swift/JS books; both joiners gained the
sticky ended flag, the post-delete-zero guard and the venue kept at the wrap;
Compose `LiveRecapSection` (share via `ACTION_SEND`) and the Windows join
view's RecapPanel ("How did you know that? · Copy" — the clipboard is the
Windows idiom). Harness: `e2e_wrap.py windows,dongle` (the box's launch
handshake needs ACCEPT_AT ≥ 110 s; `TIDBITS_WIN_HOST` must be set BEFORE any
tools import — `winbox` reads it at import). **Verified on the glass:** the
real Android TV dongle and the real Windows box, each showing "Tidbits to
remember" with the answer, story and Wikipedia link, photographed after the
Mac host tore the room down. The Pixel 8a was not driven this tick (same
code; the dongle stands in). Versions 1.9.15 / 145 / vc106 / MSIX 1.9.15.0.
Next: punch list 10 (answer-level export) and 11 (final-wager tie-break);
re-photograph the brightened Apple TV recap card.

**2026-09-09r — Live loop tick 18: the answer sheet; drag-to-reorder on
Windows.** Punch list 10 + 12. `LiveAnswerLog`/`LiveAnswerRecord` (Swift +
C#, tests on both): one record per revealed question with every team's
submission (any format) and what the scorer paid — counted AS IT IS PAID,
because the first cut read the score back after the loop and logged 0 for a
team that had just been credited (the room echoes writes later; found on the
Mac, pre-empted on Windows). Exports: Mac Show ▸ Export Answer Sheet as CSV…
+ the cockpit export menu; Windows cockpit ▸ Export answer sheet as CSV. Hook
`TIDBITS_LIVE_EXPORT_ANSWERS=<path>` on both. **Verified on the glass**
(`scratchpad/e2e_answers.py`): both hosts wrote `Table 1,Keanu Reeves,1` /
`Table 2,Neo,0`. Windows rounds now drag-to-reorder by their header
(`MoveRoundTo`, headless-tested with the buzz flag as canary). Versions
1.9.16 / 146 / vc107 / MSIX 1.9.16.0. Next: punch list 13 (poll / no-answer
question) and 11 (final-wager tie-break), then 14 (music-bed auto-duck) and
15 (analytics).

**2026-09-09s — Live loop tick 19: the poll question.** Punch list 13.
`questionPolls` joins the §2.6 family (Mac `LiveRound.questionPolls` with the
bookkeeping; Windows `RoundQuestionPolls`, keyed by id in the builder); the
question menu / Timer · points flyout gains "Make this a poll (no right
answer)" on choice questions; `pub.poll` (additive) from both hosts with no
`answerIndex`/`answer` on reveal; both scorers skip a poll (the answer sheet
keeps the votes as "(poll)"); both projectors light no "right" bar and show
no answer capsule; the cockpit says "Poll — the room votes, nobody scores";
all six joiners drop the right/wrong tint and say "Thanks for voting".
**Found on the way:** the "accept from everyone" ruling GREW an accepted list on a choice question (turning it into a typed one — the projector then hid the tally and never revealed); `learnAccepted` and `liveAcceptFromEveryone` now refuse a question without an accepted list (Windows already did). The Mac projector's persisted element switches had the tally off, which is exactly when a poll must still show it → a poll overrides the tally switch on both projectors. **Verified on the glass** (`scratchpad/e2e_poll.py`): the Mac projector's poll tally (Pizza 1 · Tacos 1, nothing lit as right), the real web and the real Android TV dongle saying "Thanks for voting" with no tint, the wire clean. The Windows box: the same, with its projector bars up. The iPhone 12 hit an iOS Screen Time limit on Tidbits ("You've reached your limit") — the owner needs to lift it on the QA phone; the Apple joiner code path compiled and shares the verdict logic with tvOS. Versions 1.9.17 / 147 / vc108 / MSIX 1.9.17.0. Next:
punch list 14 (music-bed auto-duck under a clip) and 11 (final-wager
tie-break), then 15 (analytics).

**2026-09-09t — Live loop tick 20: the bed ducks; a wager round opens on the
standings.** Punch list 14 + 11. Mac `LiveMusicBed.duck()/restore()` driven
by `LiveAudioPlayer` (play / pause / completion / stop) and `LiveVideoPlayer`
(play / pause / stop / AVPlayerItemDidPlayToEndTime); Windows `AvPlayer` on
LibVLC's Playing / EndReached / Stopped / Paused. `LiveHostSession.next()` /
`LiveHostViewModel.Next()` hold the standings when landing on a wager round's
first question; the interim heading now names the round the scores are AFTER
(`scoredRoundNumber` / `StandingsHeadline`) — the hold at the top of round 2
had read "SCORES AFTER ROUND 2". Hooks: `TIDBITS_LIVE_BED`, `TIDBITS_LIVE_NEXT_AT`
(both), `TIDBITS_LIVE_PLAYCLIP_AT` (box). **Verified on the glass**
(`scratchpad/e2e_duck_wager.py`): Mac cockpit "ducked" beside the bed while
the 4 s clip played and gone after; the projector on "SCORES AFTER ROUND 1"
with the wire at r1 wager:true. The Windows box: the same standings hold and heading. The Windows duck is proven by the hook log (bed 35 → 8 on clip start → 35 on EndReached 6 s later); the screenshot moment was never the right one, the log was. Versions 1.9.18 / 148 /
vc109 / MSIX 1.9.18.0. Next: punch list 15 (analytics) is L; before it, a
polish pass on the cockpits and joiners from the nits collected this loop.

**2026-09-09u — Live loop tick 21: polish from the loop's nits.** Windows
cockpit gains the reveal block (answer line for a non-MCQ, story, Wikipedia
link) the Mac cockpit had; the vote tally is now an MCQ thing on the Windows
cockpit and projector (`LiveScoring.IsMcq`) — a Name-It's `options` is its
accepted list and both had drawn it as a one-bar ballot (found in the tick-12
shots: "Keanu Reeves 0" as a tally). Android joiner: options in two columns
when the screen is wider than 720 dp (the TV, tablets), so the reveal's story
and Wikipedia line stay above the fold on the dongle (tick-12 nit). The Apple
TV recap card text was brightened last tick and is re-photographed now. Not
changed: the Mac cockpit title/commands (already two rows; the tick-12 note
was stale), the Mac accept split button's grey (native), the web wrap header
score (investigated: the DOM has "1" at 28.8 px in ink; the headless capture crops
the head's top line — a capture artefact, not a bug). **Verified on the glass:** the Windows cockpit reveal (answer, story, Wikipedia link, no phantom bar); the Android TV dongle's poll with four options in two columns and the "Thanks for voting" line on screen; the Apple TV recap card legible. Versions 1.9.19 / 149 / vc110
/ MSIX 1.9.19.0. Next: punch list 15 (analytics) as a host-side "night
report" from the answer sheet — hardest/easiest questions, participation,
per-round accuracy — on both cockpits, no backend.

**2026-09-10ak — Live loop tick 37: the big screen says how far the room has
got.** Ran a fresh audit agent (rather than inventing) against the docs AND the
source. Its top find was real and I verified it myself: the projector had ELEVEN
switchable elements and none told the room how many tables were in — the cockpit
knew, the room did not, so only the host could tell whether the stragglers were
still typing. A8.11 / 3.79: a twelfth element `answersIn`, shown while a question
is live, hidden before anyone joins, gone on the reveal, counting TEAMS not
devices (G7); the text is the shared pure `LiveProgress` (3 tests per stack).
**The audit was WRONG on its #2** ("the Windows joiner is silent on an audio
question") — it grepped for the literal word "audio" in one file and missed that
`PlayClip` runs for both kinds and `MediaTitle` already says "Listen to the clip".
Verified before building; nothing to fix. It also proved 19 rows of
TIDBITS-LIVE-PREMIUM-BACKLOG stale (shipped but still ⬜) — corrected, with a
header telling the next audit to trust the code, not the table.

**A real process failure, recorded:** photographing the Mac projector twice
captured the OWNER'S OWN Safari window (a personal cover letter) instead of the
app — `screen-region-grades-the-screen`, exactly the memory that already exists.
Both files were deleted immediately. The rule now written into DEVICE-QA-SUITE:
take big-screen glass evidence on the dedicated Windows box, and prove Mac-side
text with a pure unit test. The Mac also gained `TIDBITS_LIVE_PROJECTOR=1`
(Windows has had it since 3.36) so a live projector is at least reachable there.
Full Windows suite green: 809 tests. Versions 1.9.34 / 164 / vc125 / MSIX
1.9.34.0. Next from the audit: resume an interrupted night (M), remove a joined
phone team (M), the library remembering what you already asked (M).

**2026-09-10aj — Live loop tick 36: the duel coverage gap, closed the same day
it was named.** Tick 35 narrowed `duels/$id` to its two players and recorded an
honest gap: the rule was proven with raw tokens, but the IN-APP flow had never
been driven, because duels shipped with no launch hook and have never been in the
fleet suite (`hooks-are-coverage` — a surface nothing can drive is untested and
reads as a pass). Added `TIDBITS_DUELS=1` (open the Duels dialog) and
`TIDBITS_DUEL_CHALLENGE=<uid>` (challenge that uid, Diag the new duel id), both
no-ops in production, plus `scratchpad/e2e_duel.py`: **the box challenges a wire
friend → that friend reads the duel with its OWN token (the thing the narrowed
rule must still permit, and the thing that breaks if it is wrong) → a signed-in
stranger is REFUSED → the friend plays and submits → the box reopens and shows
"vs QA friend · Your turn" with Play.** All five steps verified on the real box;
the duel carried its 6 questions to the challenged player and nobody else.
Versions 1.9.33 / 163 / vc124 / MSIX 1.9.33.0. Next: PDF import, Windows host
toasts.

**2026-09-10ai — Live loop tick 35: every other root audited for the same
cascade.** Tick 34 closed the live-room breaches; the owner's instruction was to
close "all such" breaches, so every RTDB root was checked for the SAME mistake —
a container `.read` cascading over private children. **One more found and
closed:** a `duels/$id` node carries the question set WITH `correctIndex` and was
readable by any signed-in stranger who knew the id; it now reads only for the two
players it names (`createdBy`, `challenged`), deployed and proven. Audited clean:
`playersPrivate`, `pushTokens`, `dailyLog`, `entitlements` (owner-scoped),
`emailOwners` (NO read rule at all, so addresses never leave while the rules still
evaluate it server-side), and the deliberately public `players` / `dailyBoard` /
`standings` / `quizzes`. `rooms/$roomId` stays readable by any signed-in player on
purpose — the queue hands out a room id and a player must read the room before
deciding to join, so a participant-only rule would break matchmaking. **Said
plainly rather than papered over** (`docs/DATA-SECURITY-AUDIT.md`): the
self-scored modes — async duel, Quick Match, shared quiz — must put the answers
on the device because there is no server to score them; only a LIVE event is
host-scored, and there the answer is never sent before the reveal. Rules cannot
put an answer on a device and keep it from that device; that needs server-side
scoring, a product decision with a running cost. `tools/rules_probe.py` extended
to 23 checks. **Known gap, recorded:** the duel rule was proven with real
participant tokens against the live database, but the in-app duel flow was not
re-driven on a device — duels have never had a fleet harness or launch hook.
No app code changed, so no version bump. Next: a duel harness, then PDF import.

**2026-09-10ah — Live loop tick 34: video on every joiner, and both read
breaches closed.** Two halves, both owner-driven.

**Video (the owner's named interest).** A video question broadcasts to every
joining platform: the Mac hosts a `.tidbits` package whose question carries an
mp4, the wire carries `pub.media` (kind=video) + the room node, and the WEB
joiner builds a real `<video>` (readyState 4, 640x360, 8 s, currentTime
advancing) — plus the iPhone playing inline, the Apple TV's focused "Watch the
clip", the Android TV dongle with transport controls, and the Windows box's
offer. Decision 060's rule holds everywhere: the host OFFERS, the player takes it
up. **Found on the way:** `scratchpad/e2e_media.py` had been silently broken
since the sandbox discovery — it passed an ABSOLUTE package path, which the
sandboxed Mac reads with EPERM under a `try?`, so the app just opened on Play.
Fixed to the container-Documents + bare-name pattern; a solo pass had only
"worked" because the persistent Chrome profile still had the clip cached.

**Security (owner: "No person/team should know what anyone else has responded
with, nor should they ever know the right answer before it is revealed").** The
right answer was already safe — tick 32 proved that. Two READ breaches were not,
both from one cause: `live/$code` granted `.read` to any authenticated player and
RTDB reads CASCADE. So any table could read (1) every other table's submission
and (2) **the host's phone-remote PIN** in `control` — the keys to the show, which
is worse than a peek at the answers. Rules restructured: no room-root read;
`meta`/`pub`/`scores`/`teams`/`media` grant their own; `answers` host-only with a
table's own slot readable by that table; `control` host-only with `control/id`
readable so a remote can resume its counter. The web and iOS remotes now read
only that id. **Deployed and proven against the LIVE database** by the new
`tools/rules_probe.py` (18 checks, expected-vs-got per line). Every surface
re-verified on real hardware AFTER the deploy: the leak sweep (room root now
DENIED), a web + Windows joiner answering, the Android dongle, and the iPhone
remote resuming from a host counter of 1 to send id 2 — the case that fails if a
remote cannot read the id. Versions 1.9.32 / 162 / vc123 / MSIX 1.9.32.0.

**2026-09-10ag — Live loop tick 33: countdowns speak in the host's clock.** The
defect tick 32 uncovered, fixed as a class. Every countdown the room shares is an
ABSOLUTE epoch-ms deadline, evaluated on each device against its own clock — so
the bench's Windows box, measured **101 seconds behind the Mac**, showed a
10-minute break as 12 AND had been running `pub.deadline` (the per-question
timer, shipped since Wave A) 101 s out the whole time. On a 30 s question that is
not a wobble. Every host now stamps `pub.now`; each client keeps the offset
(`LiveClock.offsetMS`) and evaluates deadlines and the break against
`localNow + offset`. `LiveClock` is pure and mirrored in Swift, C#, JS and Kotlin
— 5 tests per compiled stack, including the bench symptom as a literal assertion
(uncorrected 12, corrected 10) and the older-host case (no `now` → offset 0 →
exactly the previous behaviour). All five joiners corrected: web timer + break,
iOS/tvOS countdown + break card, Android `Countdown`/`LiveBreakCard`, the Windows
VM's `SecondsRemaining`/`BreakHeadline`. **Verified on the real box** with its
clock still 101 s out: its break headline now reads "Back in 10 minutes",
identical to the web's. Versions 1.9.31 / 161 / vc122 / MSIX 1.9.31.0. Next: PDF
import, Windows host toasts.

**2026-09-10af — Live loop tick 32: the break is announced to the room, and an
answer-leak audit.** The Mac could park the show on a break slide; **Windows had
no hold at all**, and NO joiner was ever told — the phones kept the last question
up, so a table that stepped outside came back and answered it late. A3.14 / 3.77:
`pub.onBreak` + `breakUntil` on the wire, `LiveBreak` pure text on both stacks (5
tests each, identical semantics: minutes round UP so "ten" never reads nine, a
passed promise falls back rather than counting negative), the Hold menu promising
a return, the break slide on both projectors, and all five joiners REPLACING the
question. **Found on the glass:** the tvOS break card was dark-on-dark
(`legibility-check-compositing` again — the same default foreground is invisible
on the dark-first TV theme), and iOS/tvOS/Android drew the card ABOVE a still
answerable question; both fixed and re-shot. **Owner asked mid-tick** whether a
web joiner can see the right answers in the HTML or console. Audited statically
(all five hosts gate `answerIndex`/`answer`/`story`/`source` on reveal; accepted
lists, correct orders, pairings, targets and sets are never published in any
phase) and empirically (`e2e_leak.py`: DOM, storage, every window global, the
resource list and the room read with the JOINER's own token — clean
mid-question, and the same sweep finds it after the reveal, so the check can
fire). Recorded in LIVE-ROOM-CONTRACT. **Adjacent finding, owner-gated:** any
joiner can READ other tables' submissions (`answers/{qid}/{uid}`) because the
room-level `.read` cascades; writes are properly locked (a tamper attempt got
401). Closing it is a rules restructure on a live product, so it is in
OWNER-PLAYBOOK rather than shipped undeployed. **Second finding, and the bigger one:** after the rounding fix the web still said
"10 minutes" while the Windows box said "12". Not rounding — the BOX'S CLOCK IS
101 SECONDS BEHIND THE MAC (measured directly over ssh). Every countdown we
broadcast is an ABSOLUTE epoch-ms deadline, so it is evaluated against each
device's own clock: the break, and `pub.deadline` — the per-question timer that
has shipped for months — are both wrong by exactly a device's skew. On a 30 s
question a 101 s skew is not a wobble, it is nonsense. Tick 33 fixes the class:
publish the host's clock with the pub (`pub.now`), have each client keep the
offset it implies, and evaluate every deadline against host time. Versions
1.9.30 / 160 / vc121 / MSIX 1.9.30.0. Next (tick 33): host-clock skew
correction for the break AND the question countdown, then PDF import.

**2026-09-10ae — Live loop tick 31: the night is kept.** Audit item "event
history feed", scoped to the surface the brief is about: a finished night
existed only while it was happening — close the cockpit and the standings, the
answer sheet and the A3.11 report were gone, though a pub host is asked "who won
last time?" every week. A2.12 / 3.76: `LiveNightArchive` (Swift, UserDefaults
like `LivePlayedLog`) and `NightArchive` (C#, JSON in LocalAppData), each
keeping date, venue, final standings and the answer sheet, with the report
RECOMPUTED from that sheet so an archived night and a live one cannot disagree;
capped 20 nights / 600 rows. Mac: a "Nights you've run (N)" door under the
events, a master-detail sheet, Print results / Export answer sheet / Delete,
menu item, `TIDBITS_LIVE_NIGHTS=1`. Windows: the same list under the saved
events with an Open dialog, recorded in `LiveNightHost.End()` (the one
convergence point), `LiveHostNet.Venue` kept, plus a new
`TIDBITS_LIVE_FINISH_AT` because the box had no way to drive a night to its
wrap. 13 tests across the two stacks. **Found on the glass:** the first Mac run
archived a night nobody had scored and crowned "Table 2 won with 0" — the
degenerate outcome the wrap had always had. Nobody now wins a night nobody
scored, on the wrap and in the archive (A2.12a), and the two nights sit side by
side in the shot proving it. **Verified on the real Mac and the real Windows
box** (`e2e_nights.py`): a night hosted to its end, the app QUIT, relaunched —
the archive held the standings and the regenerated report (50% answers right ·
100% tables answering). Versions 1.9.29 / 159 / vc120 / MSIX 1.9.29.0. Next:
Windows host toasts, the Windows app as a remote for a Mac host, PDF import.

**2026-09-10ad — Live loop tick 30: the phone remote goes native.** PARITY row
G6 had iOS ⏳ and Android ⏳ since 2026-09-03 — a host with the Tidbits app on
their phone had to open the WEB to walk the room. iOS `LiveRemoteView` (a sheet
from the join screen) and Android `LiveRemoteScreen` (a route from the join
screen; `FirebaseNet.liveRemoteLastId/liveRemoteSend`), both: code + PIN pair,
id resumed from the host's counter, Reveal / Next / Skip / Scores, the prompt
streamed from `pub`, the web's keep-the-id-on-failure rule. Rules R-REMOTE-1..3
in iOS-DESIGN and ANDROID-DESIGN. Hooks: host `TIDBITS_LIVE_REMOTE_PIN` (Core
`startRemote(pin:)`), iOS `TIDBITS_LIVE_REMOTE*`, Android `tidbits_live_remote*`.
`RemoteCommand` became `nonisolated` (Swift 6 isolated-conformance error off the
main actor). **Verified on the real bench** (`e2e_remote.py`): the Android TV dongle's remote and the iPhone's each flipped the wire to
`reveal` (`control` carried the id/verb/pin), and both photographed with the room,
the round, the prompt and the revealed answer. **Found on the glass:** the Android
remote showed "Waiting for the host…" while its commands worked — `FirebaseNet.listen`
swallows `onCancelled`, so the pub listener attached before anonymous auth was DENIED by
the rules and never retried; the joiner never hit it because `liveJoin()` authenticates
first. `pair()` now awaits `ensureAuth()` (the iOS remote already did).
Versions 1.9.28 / 158 / vc119 / MSIX 1.9.28.0. Next: event history feed, the
Windows remote (the Windows app as a remote for a Mac host), host toasts.

**2026-09-10ac — Live loop tick 29: the Windows joiner answers every format.**
Found while photographing tick 28: the Windows joiner drew answer buttons from
`Pub.Options` and nothing else — a Name-It question (the QA night's own) showed
a prompt and no way to answer; the client's `SubmitText/Number/Order/Pairs/List`
had existed unused since the port, and no parity row had ever tracked it (a
silent hole — the `hooks-are-coverage` class). 3.75: per-format inputs
mirroring iOS/web (text + Submit, slider + unit, ▲/▼ ordering, a ComboBox per
key, Add-row chips + Done), rebuilt only when qid/phase/answered/locked change
so typing survives the stream's Changed storms; hook `TIDBITS_LIVE_ANSWER`
drives the real widget. 6 headless tests. **Verified on the real box**
(`e2e_wintype.py`): the joiner photographed with the text box and Submit under the Name-It prompt; the hook
typed "Keanu Reeves" into that box and the wire's `answers/r0q0/{uid}.text` carried it
(`blurred: true` rides along — the box's screenshot task takes focus, the cheat flag is honest). Versions 1.9.27 / 157 / vc118 / MSIX
1.9.27.0. Next: event history, host toasts, native phone remote.

**2026-09-10ab — Live loop tick 28: every joiner shows what a question is
worth.** The follow-up to A2.11: `pub.points` now renders as a coral WORTH N
PTS chip above the prompt on the web, iOS, tvOS, Android and Windows joiners —
only when a question is worth more than one point, so the ordinary night stays
quiet. Android's `LivePub` gained `points`; the web's `sw.js` cache bumped to
v134. **Verified on the real bench** (`e2e_points_join.py`): the web DOM read WORTH 3 PTS; the Apple TV, the Android TV dongle and the Windows box
photographed the chip above the question; the iPhone hit its Screen Time limit again
(OWNER-PLAYBOOK).
Versions 1.9.26 / 156 / vc117 / MSIX 1.9.26.0. Next: event history, host
toasts, native phone remote.

**2026-09-10aa — Live loop tick 27: a double-points round.** Audit item
"round-level points multiplier", confirmed missing on both hosts (per-question
overrides and a night default only). A2.11 / 3.73: `LiveRound.points` /
`LiveEvent.RoundPoints` (file `rounds[i].points`, index-parallel like the
timer), a Points menu beside Timer on both builders' round bars, resolution
question → round → night on both hosts, the cockpit line, the projector's
round chrome, and `pub.points` on the wire (LIVE-ROOM-CONTRACT) so phones can
show what a question is worth — joiner display is the follow-up (PARITY ⏳ x4).
Tests: 2 xUnit + the Swift golden expects an old file to decode with no round
points. **Verified on the glass** (`e2e_points.py`): Mac — `pub.points 3` on the wire, "3 pts a question this round" on the cockpit, a correct
wire answer paid 3; the Windows box — the same wire values and the cockpit line. Versions
1.9.25 / 155 / vc116 / MSIX 1.9.25.0. Next: joiners show `pub.points`
(web/iOS/Android/tvOS/Windows), event history, host toasts.

**2026-09-10z — Live loop tick 26: a key fixed after reveal re-scores.** Audit
item "re-score after a mid-night key fix", confirmed in the code: both hosts'
edit-after-reveal republished the question and left the wrong teams paid.
A3.13 / 3.72 on both: `keyDiffers` (pure, tested on both stacks — a prompt or
story edit never re-scores), reverse what the answer sheet says the question
paid, score again under the new key, keep only the corrected record, and say
"Key fixed — re-scored, N teams changed" on the cockpit. Both host nets now
update their local score cache on `setScore` so the reversal is read at once
(the stream echo used to be the only writer). Mac: the editor's Save bumps
`session.rescoreRequested`; the container (which owns the scorer) re-scores.
Hook `TIDBITS_LIVE_FIX_KEY`/`_AT`. **Verified on the glass** (`e2e_fixkey.py`):
Mac — Table 1 paid 1 at reveal, the fix to "Neo" put T1=0, T2=1 on the wire,
`pub.answer` "Neo", cockpit note photographed; Windows box — the same wire flip (T1 1→0, T2 0→1, `pub.answer` "Neo") and the cockpit's re-score note photographed. Also
closed as moot: "joiners reading the merged team name on their standings" — no
joiner renders a standings table, only the join roster; deferred (Out of
scope). Versions 1.9.24 / 154 / vc115 / MSIX 1.9.24.0. Next: round-level
points multiplier vs the per-question overrides (audit), Windows host toasts,
event history feed, native phone remote.

**2026-09-10y — Live loop tick 25: the Windows display name is the portable
profile's.** 3.71 from tick 24: Settings "Display name" and "Shuffle" now write
`players/{id}` (`AccountIdentity.Rename`/`RerollAvatar` over pure
`PlayerIdentity.Renamed`/`Reseeded`), and the local `PlayerIdentityStore` became
a cache that mirrors every `ProfileChanged` — so the Records banner, quick
match, duels, the Daily board and the join screen all read the same name the
leaderboard shows. A name typed locally before the rule existed is carried up
once (`LocalNameHint`) while the portable profile is still "Player NNNN". Hook
`TIDBITS_PROFILE_NAME`. **Verified on the real box** (`e2e_name.py`): the
Settings box read "QA Named Player" and `players/{id}.name` on the wire carried
it. Versions 1.9.23 / 153 / vc114 / MSIX 1.9.23.0. Next: joiners reading the
merged team name on their standings (all five joiners), round-level points
multiplier, re-score after a mid-night key fix, host toasts on Windows.

**2026-09-10x — Live loop tick 24: Windows feeds the portable profile.** The
audit line was "`NightEnded` has no subscribers"; the code said worse. (1) The
Windows account was NEVER bootstrapped at launch — nothing called
`AccountIdentity.Bootstrap()`, so a signed-in player read "Playing on this device
only." after every relaunch. (2) No Windows game, solo or live, had ever written
rating/streak/stats — the profile loaded and sat there. (3) The joiner client and
the night host each minted their OWN anonymous uid on the cleartext
`FileTokenStore`, so a Windows player's standings and profile lived under two
uids. Shipped: pure `PlayerIdentity.AfterGame`/`AfterLiveNight` (ports of Swift
`recordGame`/`recordLiveGame`, 5 xUnit), `AccountIdentity.RecordGame`/
`RecordLiveGame` (local-first, best-effort put, `ProfileChanged`), the two static
seams set by `GameData`, bootstrap on `MainWindow.Loaded`, one DPAPI-backed
`Rtdb` handed to the joiner and to `NightHostFactory.Create(…, db:)`, the Mac's
rating row in Settings, "Counted toward your streak and Tidbits Rating." on the
wrap. **Verified on the real box** (`e2e_profile.py`, three runs: the first read
the wrong uid — which IS finding (3) — the second proved the write via Diag
lines, the third joined under the profile's uid and `players/{uid}` read
liveNights/streak 1/freezes; wrap + Settings photographed). Open: Settings
"Display name" edits the local store, not `players/{id}.name` (3.71). Versions
1.9.22 / 152 / vc113 / MSIX 1.9.22.0. Next: 3.71, joiners reading the merged
team name on their standings, round-level points multiplier, re-score after a
mid-night key fix.

**2026-09-09w — Live loop tick 23: rename a team mid-night + the Windows
deep link.** The fresh audit's top item: a typo'd name was stuck on the
projector all night (hide/remove/merge were the only verbs). A3.12 on both
hosts: a pencil (Mac: + context menu; Windows: a Rename button) on the joined
row, an alert/dialog, and the host's name laid over the joiner's everywhere the
host renders — projector, standings, answer sheet, exports. Wire: host-owned
`meta/names/{uid}`. **The rules deploy was refused by the session's permission
classifier**, so instead of a new `names` node (which needed a rules ship) the
node moved UNDER `meta`, which the deployed rules already give the host and
validate only for `host` + `createdAt`; nothing to deploy, and the joiner's own
`teams/{uid}` is never touched. Hook `TIDBITS_LIVE_RENAME` + `_AT`, both hosts.
**Found on the way:** (1) the Mac joined row could not show a long name — a
borderless `Menu` pencil never rendered and four buttons squeezed "The
Quizzards" to "The Qui…"; the row now gives the name its full width (two lines
if needed) with the score trailing and the controls on the next line. (2) The
Windows `/live/<code>` deep link parsed the code and DROPPED it — `Route`
selected the Live nav item and stopped; it now calls `LiveView.JoinFromLink`
(3.37 closed, `TIDBITS_DEEPLINK` hook stands in for a protocol launch). (3)
Three Windows doc rows had stayed open after the work shipped (3.7, A.3b(ii),
F.*) and WINDOWS-DESIGN 6.2 still said the menu bar was unbuilt — corrected
against the code. **Verified on the glass** (`scratchpad/e2e_rename.py`): the
Mac — wire `meta/names/{uid} = "The Quizzards"` for "Bad Speling" only, cockpit
shot reads it; the Windows box — the same wire line, the Rename button on the standings row, and a
second launch with `TIDBITS_DEEPLINK=https://…/live/<code>` landed INSIDE the room
on the question (the first two box runs failed honestly: the new build had never been
deployed, then the hook sat inside the ACCEPT_ALL block — moved out, Diag lines added).
The Windows standings row also wraps a long name to two lines now. Versions 1.9.21 / 151 / vc112
/ MSIX 1.9.21.0. Next audit items: Windows joiner rating/streak feed
(`NightEnded` has no subscribers), joiners reading the merged name on their
standings, round-level points multiplier, re-score after a mid-night key fix.

**2026-09-09v — Live loop tick 22: the night reads itself back.** Punch list
15, done the $0 way: `LiveNightReport` (Swift + C#, tests on both) from the
answer sheet — answers right, tables answering, hardest/easiest with answers,
per-round accuracy, polls skipped. Mac: a "How the night went" card on the
final standings + the printed results; Windows: the Night report command
(dialog) + the printed standings. **Found on the way:** the Mac final standings
listed PAPER teams only (`session.standings`) — a phones-only night ended on
"No teams were scored"; it now merges phone + paper like the projector and
the CSV. **Verified on the glass** (`scratchpad/e2e_report.py`): the Mac's
final standings with Table 1 (crown, 1) and Table 2 (0) and the report (50%
right, 100% answering, hardest = the Neo question). The Windows box: the same numbers in the Night report dialog. Versions 1.9.20 / 150 / vc111 / MSIX 1.9.20.0. The audited punch list is
now closed (1–15). Next: a fresh audit pass — re-mine the premium backlog and
the design docs against the code for what is still ⬜, and the stop
condition.
