# Game Center — Setup & Wiring (full field reference)

Everything needed to stand up Game Center in App Store Connect (ASC). The code
side is **done and shipping**; this doc is the owner checklist — every field,
every ID, and which image goes where. **IDs must match
`Core/Services/GameCenterManager.swift` verbatim (case-sensitive).**

All images live in `tools/branding/gamecenter/` (regenerate with
`tools/branding/make_leaderboard.py` + `make_achievements.py`). Every image is
**1024×1024, RGB, no transparency**, which Apple requires since 2026.

---

## 0. What the app already does (code — done)

- Entitlement `com.apple.developer.game-center`.
- Authentication at launch, and it **presents the sign-in sheet** when needed.
- **Leaderboards** submitted on game-end (classic all-time and weekly, daily
  streak). Only a standard Classic round counts: saved quizzes, expedition
  stages, and story replays never post.
- **9 achievements** reported from the shared `RecordsStore`.
- **Dashboard** (Settings → "Leaderboards & Achievements") + **access point**
  (shown on menus, hidden in a game).
- **Challenges**: the app registers an activity listener and, when a player taps
  "Play" on a challenge, launches Classic. (Enable "challengeable" in ASC — §4.)

All safe no-ops until a player authenticates.

---

## 1. Xcode capability (once)

Target **TidbitsTrivia** → **Signing & Capabilities** → confirm **Game Center**
is listed (reads from the entitlement). Archive once so it registers on the App
ID. The same config serves **iOS and tvOS** (one App ID, Decision 013).

---

## 2. Leaderboards (×2)

ASC → app → **Features → Game Center → Leaderboards → +**. For each, four screens:

### Screen flow (same for both)
| Screen | Field | Value |
|---|---|---|
| Choose Type | — | **Classic Leaderboard** |
| Add Leaderboard | Reference Name | (internal — see table) |
| | **Leaderboard ID** | (exact — see table) |
| Choose Score Format | Score Format | **Integer (1, 100, 0, -5, 999)** |
| | Score Range | leave blank |
| | Score Submission Type | **Best Score** |
| | Sort Order | **High to Low** ⚠️ (defaults to Low to High — change it) |

### The two leaderboards
| Reference Name | **Leaderboard ID** | Localization Display Name | Score Format Suffix | Image |
|---|---|---|---|---|
| Classic High Score | `tidbits.classic.high` | `Classic High Score` | `points` | `leaderboard-classic-high.png` (star) |
| Daily Streak | `tidbits.daily.streak` | `Longest Daily Streak` | `days` | `leaderboard-daily-streak.png` (bolt) |

### Leaderboard Localization (required — at least English)
After Create, add a localization (**English (U.S.)**):
| Field | Classic High Score | Daily Streak |
|---|---|---|
| Display Name (≤30) | `Classic High Score` | `Longest Daily Streak` |
| Description (≤120) | `Your best single Classic-mode score.` | `Your longest run of consecutive Daily Tidbits.` |
| Score Format Suffix (≤15) | `points` | `days` |
| Score Format | Integer | Integer |
| Image (512×512) | `leaderboard-classic-high.png` | `leaderboard-daily-streak.png` |

---

## 3. Achievements (×9) — ✅ CREATED 2026-08-04

All nine exist in App Store Connect with English localizations, created by
`tools/gc_achievements.py` from the tables below rather than by hand. The script is
idempotent — it skips anything already present — so a re-run after a partial
failure is safe. Verified: the nine `vendorIdentifier`s read back from the API
match the nine ids the shipped app reports, exactly.

`tools/gc_assets.py` keeps every leaderboard's and achievement's text and art
matching this repository (images uploaded 2026-12-23).

### Review (the part that was missed until 2026-12-23)

`asc_release.py` submits only the app version, so for months no leaderboard or
achievement ever reached App Review and players saw none. An app's **first**
achievements must travel with a Game Center app version. `tools/gc_submit.py
<vendor id>...` adds items to the iOS draft submission; the next iOS ship reuses
that draft and adds the version. **Check the draft before shipping:** 2 boards
and 9 achievements are in it now. New Game Center items need the same step.

### The original spec (kept — it is what the script encodes)

ASC → **Features → Game Center → Achievements → +**. Per achievement: a create
step, then an English localization. **Points total = 285** (Apple's cap is 1000).

### Create-step fields (per row)
- **Reference Name** (internal) · **Achievement ID** (exact) · **Point Value**
- **Hidden**: No (all visible) · **Achievable More Than Once**: No

| Reference Name | **Achievement ID** | Points | Image |
|---|---|---|---|
| First Tidbit | `tidbits.ach.firstgame` | 10 | `ach-firstgame.png` (sparkle) |
| Flawless | `tidbits.ach.perfect` | 25 | `ach-perfect.png` (check) |
| Centurion | `tidbits.ach.century` | 25 | `ach-century.png` (diamond) |
| On a Roll | `tidbits.ach.streak7` | 25 | `ach-streak7.png` (flame) |
| Devoted | `tidbits.ach.streak30` | 50 | `ach-streak30.png` (crown) |
| Renaissance | `tidbits.ach.fullpie` | 50 | `ach-fullpie.png` (pie) |
| Sharpshooter | `tidbits.ach.sharp` | 25 | `ach-sharp.png` (target) |
| Explorer | `tidbits.ach.explorer` | 25 | `ach-explorer.png` (arrow) |
| Scholar | `tidbits.ach.scholar` | 50 | `ach-scholar.png` (book) |

### Achievement Localization (English (U.S.), per achievement)
| ID | Title (≤30) | Pre-earned Description (≤120) | Earned Description (≤120) |
|---|---|---|---|
| `tidbits.ach.firstgame` | `First Tidbit` | `Play your first game.` | `You played your first game.` |
| `tidbits.ach.perfect` | `Flawless` | `Finish a round of 7+ questions with 100% accuracy.` | `A perfect round — every answer right.` |
| `tidbits.ach.century` | `Centurion` | `Answer 100 questions correctly.` | `100 correct answers and counting.` |
| `tidbits.ach.streak7` | `On a Roll` | `Keep a 7-day daily streak.` | `Seven days in a row.` |
| `tidbits.ach.streak30` | `Devoted` | `Keep a 30-day daily streak.` | `Thirty days in a row — devoted.` |
| `tidbits.ach.fullpie` | `Renaissance` | `Earn a knowledge wedge in all eight domains.` | `A full pie — mastery across every domain.` |
| `tidbits.ach.sharp` | `Sharpshooter` | `Win a Stake round where every confidence chip lands.` | `Perfectly calibrated — every chip landed.` |
| `tidbits.ach.explorer` | `Explorer` | `Play ten different game modes.` | `Ten modes explored.` |
| `tidbits.ach.scholar` | `Scholar` | `Answer 1,000 questions correctly.` | `1,000 correct — a true scholar.` |

Each localization also needs the **512×512 image** from the table above.
`century`, `scholar`, `streak7`, `streak30`, `fullpie`, and `explorer` report
**partial progress** (they fill gradually); the rest unlock at 100%.

---

## 4. Challenges (created by script, Decision 070)

`tools/with_asc.sh /usr/bin/python3 tools/gc_challenges.py` creates what is
missing and re-links the rest:

| Item | ID | Built on |
|---|---|---|
| Leaderboard, resets weekly | `tidbits.classic.weekly` | new, 2026-12-23 |
| Challenge (repeatable) | `tidbits.challenge.classic` | that leaderboard |
| Activity (the "Play" deep link) | `tidbits.activity.classic` | the same leaderboard |

Apple's rule: a repeatable challenge needs a leaderboard that resets. The app
submits every Classic score to both `classic.high` and `classic.weekly`. "Play"
arrives at `GameCenterManager` as the activity and starts Classic on iPhone,
iPad, Apple TV, and Mac.

**Trap:** App Store Connect accepts a challenge's leaderboard on create and on
PATCH of the challenge, then drops it. Only
`.../relationships/leaderboardV2` sets it. The script reads it back.

**Before review:** the weekly board resets at its start weekday and time
(Wednesdays 1:45 PM MT now; move it to Monday). The new board, challenge, and
activity must go into the review submission with the app version.

**Testing on a device** (debug launch doors, inert unless set):
`TIDBITS_GC_DUMP=1` with `devicectl ... launch --console` prints the
definitions; adding `TIDBITS_GC_CHALLENGE=1` opens Apple's create screen.
The two test accounts must be Game Center friends.

**Not yet working (2026-12-23):** with a leaderboard linked, the create screen
says "Cannot Connect" (both boards, up to 15 minutes after linking). Before the
link it loaded, with no Duration and Start greyed out. Retest later.

---

## 5. Multiplayer activities — deferred (not now)

Game Center "play together" **Activities** are a Game-Center-mediated multiplayer
matchmaking surface (party codes, matchmaking; §4's one activity only deep-links Classic).
We're **skipping it for launch**: Tidbits' multiplayer is
the local **Bonjour buzzer** (offline-first) plus a planned **Supabase**
cross-platform layer (Decision 020/023) — Activities would fork that story and is
Apple-only (no web/Android reach). Revisit only if a Game-Center-native "find a
remote opponent" entry point is wanted later. No ASC config, no code.

---

## 6. Test with a Sandbox account

1. Device **Settings → Game Center** → sign in with a **Sandbox Apple ID** (ASC →
   Users and Access → Sandbox), or use a TestFlight build.
2. Launch the app — the sign-in sheet appears; the access point badge shows on
   the home screen.
3. Play a Classic + a Daily → Settings → "Leaderboards & Achievements" → confirm
   the score posted and "First Tidbit" unlocked.
4. Reset test state via leaderboard score deletion in ASC /
   `GKAchievement.resetAchievements()`.

---

## 7. Image manifest (`tools/branding/gamecenter/`)

| File | Used for | Mark |
|---|---|---|
| `leaderboard-classic-high.png` | LB `tidbits.classic.high` | star |
| `leaderboard-daily-streak.png` | LB `tidbits.daily.streak` | lightning bolt |
| `ach-firstgame.png` | First Tidbit | sparkle |
| `ach-perfect.png` | Flawless | check |
| `ach-century.png` | Centurion | diamond |
| `ach-streak7.png` | On a Roll | flame |
| `ach-streak30.png` | Devoted | crown |
| `ach-fullpie.png` | Renaissance | pie |
| `ach-sharp.png` | Sharpshooter | target |
| `ach-explorer.png` | Explorer | arrow |
| `ach-scholar.png` | Scholar | book |

All are the app icon with the period swapped for the mark — 512×512 RGB, no alpha.

---

## Gotchas

- **#1 failure mode is an ID typo** between ASC and the code — exact, case-sensitive.
- Leaderboard/achievement config goes live **with the app version's review**;
  in Sandbox/TestFlight it works before release.
- Android has **no Game Center** (Google Play Games is the future analog) — these
  are Apple-only in `PARITY.md`.

**Not in 1.10.1 (owner, 2026-12-24):** the weekly board, challenge, and activity
wait until a challenge is seen working. The app already sends weekly scores,
which go nowhere until that board is approved.

