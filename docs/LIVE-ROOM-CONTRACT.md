# Tidbits Live / Trivia Night — cross-platform room contract (Firebase RTDB)

The one backend that powers BOTH products (Decision 044): a **Mac-hosted Tidbits
Live** event (the marquee) AND a casual **Trivia Night** hosted from **any**
platform — iOS / iPadOS / tvOS / Android / **web**. Players on all six surfaces
join the same `live/{code}` room. One backend all reach: **Firebase RTDB** (project
`tidbits-trivia-f2ddb`, the same non-secret config as `js/firebase-config.js`).
GameKit is Apple-only and mDNS/TCP can't reach a browser, so RTDB is the only
common denominator.

**Hosts** (own `meta`/`pub`/`scores`): Trivia Night — `LiveHostNet`+`LiveNightHost`
(Apple), `FirebaseNet` host methods+`NightHostScreen` (Android), `js/firebase.js`
host methods+`openNightHost` (web). Tidbits Live — `MacLiveHostNet` (macOS only).

Swift source of truth: `TidbitsTrivia/Core/Networking/LiveRoom.swift` +
`FirebaseRTDB.swift`. Web mirror: `js/live.js`. Android mirror: `FirebaseNet.live*`.
**Additive-only** — never repurpose a key.

**Join surfaces (all built 2026-07-03):**
- **web** — `js/live.js`, route `#/live/CODE`.
- **iOS/iPadOS + tvOS** — the shared Core `LivePlayerClient` (@MainActor @Observable
  on the `FirebaseRTDB` REST client) behind `LiveJoinView` (iOS) / `TVLivePlayerView`
  (tvOS).
- **Android** — `FirebaseNet.live*` (real Firebase SDK) behind `LiveRoomScreen`.
- **Unified "Join a game"** (iOS/tvOS/Android): one code box probes `live/{code}/meta`
  (`FirebaseRTDB.exists` / `FirebaseNet.probeLive`); a hit opens the Live player, a
  miss falls back to the LAN Trivia Night. Web is Live-only (no mDNS in a browser).

## Tree — `live/{code}`

`{code}` is a 4-char room code (alphabet `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`,
no confusable chars) shown on the big screen for players to enter.

| Path | Writer | Shape |
|---|---|---|
| `meta` | host | `{ host: uid, createdAt: ms, name, venue, state: "lobby"\|"live"\|"ended" }` |
| `pub` | host | the live question state players render (see below) |
| `scores/{uid}` | host | integer — a team's running score (host owns scoring) |
| `teams/{uid}` | that player | `{ name, joinedAt: ms }` |
| `jokers/{uid}` | that player | `{ round: Int (0-based), ts? }` — A2.14: the round this table doubles; the host locks a round's picks when its first question goes out |
| `answers/{qid}/{uid}` | that player | `{ choice?, text?, number?, order?:[Int], pairs?:[Int], list?:[String], ts, sv }` |
| `control` | any player (the host's phone remote, G6) | `{ id, verb, pin }` — the host READS and decides; never writes `pub` |
| `remoteAck` | host | `{ id, to, reason: "pin"\|"rest" }` — a refused command, so that phone (`to` = its uid) can say so |
| `media/{id}` | host, ONCE per room | `{ kind: "audio"\|"video", mime, bytes, b64 }` — Decision 060; `bytes` ≤ 3,000,000, `b64` ≤ 4,200,000 chars (rules-validated) |

### `pub` (host-published, players stream it) — ALL question types
```json
{
  "round": 1, "roundTitle": "History",
  "qid": "r0q3", "qNum": 3, "qTotal": 5,
  "phase": "question",            // intro | question | reveal | ended
  "prompt": "…", "format": "classic",
  "options": ["A","B","C","D"],   // MCQ / picture / this-or-that / odd-one-out
  "answerIndex": 2,               // ONLY present in phase "reveal" (MCQ)
  "imageURL": "…",                // pictureId
  "numeric": {"min":,"max":,"step":,"unit":""},   // closestCall (NOT the answer)
  "orderItems": ["…"],            // ordering (SHUFFLED; correct order withheld)
  "matchKeys": ["…"], "matchValues": ["…"],       // matching (values SHUFFLED)
  "enumTarget": 8,                // enumerate (how many in the set)
  "picture": { "kind": "image", "url": "room:<id>", "mime": "image/jpeg", "bytes": 108000 },   // Decision 060: the FULL picture as a room node (absent when imageURL is all there is)
  "story": "…",                                        // REVEAL ONLY: the story behind the answer (the learning payoff)
  "source": { "title": "Lydia", "url": "https://en.wikipedia.org/wiki/Lydia" },   // REVEAL ONLY: the Wikipedia article it came from — every joiner and projector says "learn more"
  "media": {                      // Decision 060: the question's clip, OFFERED to every joiner (absent = no clip)
    "kind": "audio",              // "audio" | "video"
    "url": "room:<id>",           // a direct https FILE link, or room:<id> → live/{code}/media/{id}
    "mime": "audio/mp4", "name": "golden-beep", "bytes": 1644,
    "startedAt": 1757000000000    // epoch ms of the host's Play — absent until the host plays
  }
}
```
**`media` (Decision 060).** A joiner that sees `media` shows an offer ("Listen
to the clip" / "Watch the clip", with the name and size). It fetches a `room:`
node ONCE — when the host's `startedAt` appears or the player taps, whichever
first — decodes `b64` into a blob, and plays it in a native `<audio>`/`<video>`
(AVPlayer / Media3). Nothing plays until the player taps; the host's `startedAt`
readies the clip and positions it at the room's offset. The element survives
`pub` re-renders (recreating it restarts the clip). `url` is never `tidbits-media:`.
**`poll` (2026-09-09).** A POLL question: the room votes, there is no right
answer, nobody scores. The host publishes `poll: true` on the frame and, on
reveal, NO `answerIndex` and NO `answer`; the projectors show the tally with
no "right" bar; a joiner says "thanks for voting" instead of a verdict.
Additive; an older joiner simply sees a reveal with no answer.

**`answer` + `difficulty` (2026-09-09).** `answer` is the correct answer as a
LINE for every format (`answerIndex` only ever covered MCQ), published on
reveal only; `difficulty` is the question's 1…5, always. Both additive. They
exist so a joiner's WRAP can teach: "Tough ones you nailed" (difficulty ≥ 4,
credited by the host's score write) and "Tidbits to remember" (the answer,
the story, the source for what the table did not get). Every host publishes
them; a joiner decides "nailed" from its own score, never by re-scoring.

**`story` + `source` (reveal only, 2026-09-09).** The charter is learning, and
the wire had never said where a fact came from: the Mac cockpit alone sent
`story`; the Apple Trivia Night host, the Windows host, the web host and the
Android host sent neither. Every host now publishes both on reveal (and never
before — the source names the answer). Joiners show "Learn more on Wikipedia ·
<title>" as a link (web, iOS, Mac, Android, Windows) or name the article (tvOS
cannot open a browser); both projectors add "From Wikipedia · <title>" under
the story, on the story's switch; the Mac cockpit links it for the host.

**`points` (2026-09-10).** What a correct answer is worth right now — the
question's override, else the round's value (a double-points round, A2.11),
else the night's setting. Published on every question pub by the macOS and
Windows hosts; absent from an older host and on a poll. Joiners may show it
("3 pts"); none score from it — scoring stays on the host.

**`meta/names/{uid}` (host renames, 2026-09-09).** A host-owned string (≤ 40
chars) laid over `teams/{uid}/name` by the host's own clients (macOS + Windows
cockpits, projectors, exports). It lives under `meta` because the deployed rules
already give `meta` to the host and validate only `host` + `createdAt`; the
joiner's `teams/{uid}` is never rewritten. Joiners decode `meta` as an object and
ignore the child (a REST stream delivers a rename as a put at `/names/<uid>`,
which the joiners' `applyMeta` path switch drops by design); reading the merged
name on the phones' standings is a later, additive step.

**`picture` (Decision 060, pictures).** A store-only picture whose ≤ 800 px JPEG is
over ~30 KB is written ONCE to `live/{code}/media/{id}` (`kind: "image"`) and
referenced from `pub.picture`; `imageURL` then carries a SMALL fallback (≤ 320 px,
~20 KB data URL) so a joiner that predates this key still shows a picture, and a
joiner that reads `picture` shows the fallback while it fetches the node once per
question. An https twin, or a small picture, still rides in `imageURL` alone.
Nothing about a picture is re-sent on a state change any more.

**Costs, measured 2026-09-09 (Mac host on an office connection; the venue's
Wi-Fi, not Firebase, is the bottleneck in a room):** a 2.87 MB clip is a
3.83 MB node; one client fetched it in 0.47 s; 10 concurrent clients in 0.83 s
wall (median 0.62 s); **40 concurrent clients in 2.53 s wall (median 1.98 s,
p90 2.14 s), 60 MB/s aggregate, 153 MB moved** — the burst the owner asked
about is fine on the server side. A store-only PICTURE is different: it rides
INSIDE `pub` as a data URL (measured 108 KB for a 266 KB photo, downscaled),
and `pub` is re-sent to every streaming phone on every state change — question,
timer, lock, reveal — so one picture question costs each phone ~400 KB and a
13-picture night for 40 phones ~225 MB, and every host click pushes a 4 MB
burst before anyone sees the reveal. Pictures over ~30 KB belong on the same
once-written node (next). Hosts differ in ENCODING only: the Mac re-encodes (AAC `.m4a`, H.264 640x480
`.mp4`) to get under the cap; Windows sends an MP3/M4A/AAC/MP4/M4V as it is and
refuses anything else or over the cap, saying so under the Play button.
`qid = "r{roundIndex}q{questionIndex}"` is stable across reveal/advance so answers
key cleanly. **Every question type is playable** — only the field(s) for the current
`format` are set. **Nothing that could leak the answer is ever published** (correct
order, pairings, accepted text, the enumerate set): the host **auto-scores on reveal
from its own local `Question`** — MCQ/picture exact, numeric proximity, ordering/
matching partial credit, type-answer via alias-match, enumerate by unique set members.
`answerIndex` is withheld until reveal. The per-question ordering/matching shuffle is
fixed once (publish == reveal) so submitted indices stay valid. The scorer is mirrored
in `LiveNightHost.score` (Swift), `liveScore` (Kotlin), `nhScore` (JS). Tidbits Live
(Mac) publishes the same fields but keeps its manual/referee scoring.

**`jokerRounds`** (A2.14, 2026-09-10) — `[{index, title}]`, the rounds a table can
still play its joker on: every round after the one in play, minus the wager
round. Present only while the event has the joker and a round is still ahead;
absent otherwise, so an older client never sees it. A table answers by writing
`jokers/{uid}`.

## Security rules (`database.rules.json` → `live`)

- **Host owns** `meta` / `pub` / `scores` — write gated on `meta/host === auth.uid`.
  First `meta` write (room creation) is allowed because `!data.exists()`.
- **Players own** their `teams/{uid}` and `answers/{qid}/{uid}` — write gated on
  `auth.uid === $uid`.
- **An answer is taken only for the question in play**: `pub/qid` is its `{qid}`,
  `pub/phase` is `question`, `pub/locked` is not true, and `sv` is the server's
  own timestamp. Only the host's own answer may omit `sv`.
- **Host owns `media/{id}`** (same gate as `pub`), and the rules VALIDATE the
  cap — a node over 3 MB raw / 4.2M base64 chars is refused server-side, so a
  host build with a wrong cap cannot push the room over the free tier.
- **Any player may write `control`** (the phone remote requests; the host
  decides by PIN and command id — `LiveRemote.accepted`) — but only the HOST may
  READ it, because the node carries the remote's PIN. A remote reads
  `control/id` alone to resume its counter (RTDB reads cascade DOWN, never up).
- **`jokers/{uid}` is the table's own** (write and read gated on `auth.uid === $uid`);
  the host reads the node and may clear it on a fresh night (a reused code must
  not inherit last week's picks). Proven by `tools/rules_probe.py`.
- **`answers` is host-only to read**; a table may read `answers/{qid}/{uid}`
  only when that uid is its own. The host streams the whole node to score.
- **There is NO blanket read on the room root.** `meta`, `pub`, `scores`,
  `teams` and `media` each grant it for themselves. A read granted at the root
  cascades to every child, which is exactly how one table could read another's
  answers and the host's remote PIN (both closed 2026-09-10).
- **Room teardown**: a `live/{code}` root write matches only the host deleting the
  whole subtree (`!newData.exists()`).
- Everything requires anonymous auth (`auth != null`); no accounts, no PII.

> **Deploy step (owner):** these rules ship in `database.rules.json` but must be
> pushed to the project — `firebase deploy --only database` (or paste in the
> console). Until deployed, `live/*` writes are denied by default. The existing
> `rooms/*` Quick Match rules are unchanged.

## `now` — the host's clock (2026-09-10)

Every countdown the room shares is an ABSOLUTE epoch-ms deadline (`deadline`,
`breakUntil`), so each client used to evaluate it against its own clock. Measured
on the bench: the QA Windows box runs **101 seconds behind** the Mac, and the same
10-minute break read "10 minutes" on the web and "12 minutes" there. A 30-second
question timer is wrong by the same amount, which is not a wobble — it is nonsense.

Every host now stamps **`pub.now`** — its own clock, epoch-ms, at publish. A client
keeps the offset that implies (`LiveClock.offsetMS`) and evaluates every deadline
against `localNow + offset`. The field is additive: a pub without it yields offset
0, which is exactly the old behaviour, so an older host still works.

`LiveClock` is pure and mirrored in Swift, C#, JS and Kotlin (5 tests per compiled
stack, including the bench symptom itself: 12 → 10). Verified on the real box —
with its clock still 101 s out, its break headline now matches the web's exactly.

## What a joiner can read (measured 2026-09-10)

The owner asked whether a web player can find the RIGHT ANSWER in the page.
**They cannot, and it is not a UI trick — the answer is never sent.** Every host
(macOS, Windows, web, Android, Apple night) gates `answerIndex`, `answer`,
`story` and `source` on `revealed`; a typed question's `accepted` list, an
ordering's correct order, a matching's pairs, a closest's target and an
enumerate's items are NEVER published in any phase — `orderItems`/`matchValues`
ship SHUFFLED and `numeric`/`enumTarget` carry only the range and the count.
Scoring happens on the host against its own local `Question`.

Proven on the real web app (`scratchpad/e2e_leak.py`), during the question phase,
against a Name-It whose answer is "Keanu Reeves": the rendered DOM, `localStorage`,
`sessionStorage`, every enumerable `window` global, and the room node read with the
JOINER's own credentials all contain no trace of it, and the live page fetches no
corpus to look it up in. The pub a joiner holds mid-question is exactly:
`qid · round · roundTitle · qNum · qTotal · phase · prompt · format · difficulty ·
points`. After the reveal the same sweep finds it in the DOM and on the wire —
the check can fire, so the clean result means something.

**Closed 2026-09-10 (owner: "No person/team should know what anyone else has
responded with, nor should they ever know the right answer before it is
revealed").** Two read breaches, both caused by the same thing — the room root
granted `.read` to any authenticated player, and RTDB reads CASCADE:

1. **Every table could read every other table's submission.** Writes were always
   locked to the owning uid (a tamper attempt gets 401), but reads were open.
2. **Every table could read the host's phone-remote PIN**, which lives in
   `control` — the keys to the show, not just a peek at the answers.

The room root read is gone. `meta`, `pub`, `scores`, `teams` and `media` grant
their own; `answers` is host-only with each table's own slot readable by that
table; `control` is host-only with `control/id` readable so a remote can still
resume its counter. Deployed and PROVEN against the live database by
`tools/rules_probe.py` — 18 checks, each stating what it expects and what it got,
so a rule that silently loosens is a failing check rather than a quiet regression.
Re-run it after every `firebase deploy --only database`.

Every other RTDB root was audited for the same cascade mistake at the same time —
see **`docs/DATA-SECURITY-AUDIT.md`** for the per-root table, the one duel rule it
also closed, and an honest note on what rules cannot fix (a self-scored duel or
Quick Match must put the answers on the device; only a live event is host-scored).

## Verification

`FirebaseRTDB` was proven end-to-end against the **live** project (swiftc
self-test): anon auth → put → get → patch → roster read → SSE stream → delete all
pass. The full multi-device Live flow (Mac host + phone/web join) needs the rules
deployed + real devices — see the device checklist in the join-surfaces work.
