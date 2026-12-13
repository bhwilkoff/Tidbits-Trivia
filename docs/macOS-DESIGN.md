# Tidbits Trivia — macOS Design (BINDING)

**Status: binding — foundation built; shell + Tidbits Live in progress.**
macOS is a live scope (Decision 042). The native Mac target now COMPILES
and LAUNCHES the `NavigationSplitView` shell (foundation committed
2026-07-03); the detail columns are still placeholders. This doc is the
contract to **build against**; quote the rule before adding any window,
view, sheet, command, or engine path. Amend, never silently contradict.

Division of labor: **this doc** = the binding macOS contract.
**`macos-platform-patterns` skill** = the mechanics + failure modes.
Shipping/submission = `docs/CLOUD-SUBMISSION.md` +
`cloud-appstore-submission` (`.pkg` signing, `-f platform=mac`) — not
duplicated here. **The Mac app is NOT the iOS app resized** — it is a
pointer + keyboard + menu-bar + resizable-window app that reuses Core
verbatim and rebuilds only the shell.

The Mac app is **two things** (Decision 043): **PART A — Tidbits Live**, a
Mac-exclusive pub/event trivia emcee system the touch/TV/web platforms
can't host; and **PART B — the parity face** (Play / Records / Create /
Trivia Night / everything iOS+tvOS do). Build order is parity-led: the
Part B shell + core screens first, then Part A layered on top.

---

# PART A — Tidbits Live (the Mac-exclusive event system, BINDING)

*A host/emcee dashboard that runs a live pub/bar/event trivia night: the
Mac drives a projected big screen while teams answer on phones. Grounded in
the competitive research (`docs/EVENT-TRIVIA-COMPETITIVE.md`) and the locked
scope (Decision 043). Every event surface quotes a rule here.*

## §A0 — Thesis & the three locked decisions

A0.1 **Why Mac-only.** An emcee cockpit needs a pointer+keyboard+menu,
multi-window (host cockpit on the laptop, big-screen output on the
projector), local-network hosting, a filesystem for event documents and
printable fallbacks, and long-running live control — things the
touch/TV/web platforms structurally can't host. Do not port a touch idiom
(a full-screen modal builder, one-pane nav) into it.

A0.2 **Serverless (Decision 043).** MVP is single-venue over the local
network + optional Firebase (the online-match transport). **No backend
in v1.** Cross-venue/season leaderboards and venue lead-capture are
deferred until a backend is a deliberate later decision — do not build a
server, and do not design a surface that requires one.

A0.3 **Tidbits-native rounds first (Decision 043).** Formats render in the
sticker-book design language (`chunkyCard`, the six pops, the type ramp) —
NOT game-show boards. Jeopardy/Feud/Wheel "show mode" is Phase C, gated
behind its own rules; never let it leak into the MVP round system.

## §A1 — Scenes & the two-surface split (load-bearing)

A1.1 **Tidbits Live is its own scene family**, distinct from the Part-B
`WindowGroup`. The event opens a **document-backed host window** (the
cockpit) plus a **separate big-screen output window** targeted at the
projector/second display. The cockpit and the big screen are DIFFERENT
views of one live event model — never the same view mirrored (the host
sees controls + upcoming questions + the answer key; the room must not).

A1.2 **The big-screen output is ten-foot UI.** It obeys the tvOS-grade
legibility bar (large type, high contrast, team names + scores readable
across a loud room), reusing the `mobile-first-density-design` "focus does
the work" discipline. It shows only: the current question/media, the QR +
join code, and the team leaderboard — never host-only affordances.

A1.3 **The event is a REFERENCE document, not a copy** (Rule 11: Library ≠
Project). The app-global **question library** (the corpus + the host's
saved questions) is SwiftData; a **saved event** is a `.package`-style
document that *references* library questions + its own edits — it never
re-hosts the corpus. A weekly night is a duplicated event document.

## §A2 — The event builder

A2.1 **An event is an ordered list of named rounds; a round is an ordered
list of questions.** First-class round + question objects (the wedge
against Crowdpurr, which has no round object). Reorder/clone rounds and
questions by drag (native `.draggable`/`.dropDestination`).

A2.2 **Three ways to fill a round, all yielding EDITABLE questions**
(`learning-orientation-design` — never a one-tap finished night): (a) pull
from the 20k+ corpus by category/difficulty; (b) **AI-generate** a themed
round via `DelightfulQuizGenerator`, which the host then edits; (c) hand-
author. Every generated question lands in the editor for the host to
approve/fix — automate the mechanical, preserve the editorial judgment.

A2.4 **Every round opens to a question list, and every question opens to an
editor.** A round row in the builder is expandable: it lists its questions
(prompt + correct answer + difficulty), and each one opens a full editor —
prompt, the four options with the correct one picked, category, difficulty,
explanation, accepted free-text answers, and the format-specific payload
(numeric closest / ordering / matching / enumeration / picture URL / the
attached audio-video clip). "Add question" hand-authors a new one in the same
editor. Reorder + duplicate + delete are per-question, by drag and by menu.
**Why:** A2.2 already promised "all yielding EDITABLE questions"; without this
surface the promise was false — a host could add a round and then had no way to
fix a single bad question in it. That is the difference between a generator and
an authoring tool, and it is the `learning-orientation-design` gate: automate the
mechanical, preserve the editorial judgment.

A2.5 **An event round-trips as a file.** Export an event (and import one back)
as a single self-describing JSON document, plus CSV import for a question bank.
A host's night is their work product; it must survive a reinstall, move between
their Mac and their Windows box, and be shareable with a co-host.

A2.6 **The builder names what the room has already heard** (2026-09-09). A
saved night is meant to be re-run, and re-run verbatim it asks the same
questions to the same regulars. Every question a HOSTED night shows (not what
the builder pulled — pulling is not asking) is logged with the date and the
night's name; the builder puts "Asked 6 days ago · Friday Pub Quiz" under such a
question, a round header counts them with "Swap them for fresh ones", and each
question's menu has "Swap for a fresh one" — a bank question of the same
format and category that neither the room has heard nor the night already
holds, in the same seat. A bank draw itself puts heard questions last, and is
never short because of it (a short round is worse than a repeat). The host
decides; nothing is swapped without a click.

A2.7 **A night is a template for the next one.** "Duplicate" on a saved event
makes a copy that lives as its own night; on a recurring event the same
command reads "Clone for next <weekday> with fresh questions" and, having
copied, swaps every question the room has heard (A2.6). Both are also under
File. The event list is the host's season, not a single Friday.

A2.8 **A question can carry its own clock and its own worth** (2026-09-09).
The round sets the timer and the night sets points-per-correct; a single
question may override either — the closer, the bonus, the one that needs a
minute — from the question's menu ("Timer for this question", "Points for this
question"; "Round default" / "Night default" clears it). The builder row shows
"45 s · 3 pts", the cockpit says "45 s for this one · 3 pts for this one" over
the prompt, the timer arms with the override and every scoring path (auto,
manual mark, accept, buzz) pays it. Stored index-parallel to the questions
(LIVE-EVENT-FILE §4) so the night travels with them.

A2.9 **A question can carry a host note of its own** (2026-09-09). The round
note (A-Wave A) is for the round; a pronunciation, a "call on the table by the
window", a story to tell before the reveal belongs to ONE question. The editor
has a "Host note (only you see it)" field; the builder row shows it under the
prompt; the cockpit shows it in its own blue bubble beside the round note (the
Mac's sit under the prompt, Windows' above it — each shell's idiom). Never on the wire — it is the host's cue, not
the room's. Stored index-parallel like the overrides (LIVE-EVENT-FILE §2.6).

A2.3 **Round formats (MVP set), Tidbits-native:** MCQ, True/False, Picture,
Nearest-Wins (numeric — also the tie-break unit), Ordering, Wager (Stake),
Poll/Majority. Audio round and Fastest-Finger (speed scoring) are Phase B.
Each format reuses the existing `GameMode`/question shapes where one maps.

A8.11 **The big screen says how far the room has got** (2026-09-10). "3 of 8
answered", on the slide, while a question is live. The cockpit has always known
this; the ROOM did not, so only the host could tell whether the stragglers were
still typing — and a room that cannot see the count cannot chivvy its own
slowest table. It counts TEAMS, not devices (G7), it is hidden before anyone has
joined ("0 of 0 answered" on a projector is noise) and it disappears on the
reveal, when it stops being news. Like every big-screen element it is a switch
(A8.7); the text is one pure function shared with Windows, so the two projectors
cannot word it differently.

A2.15 **The round scoreboard shows MOVEMENT, and opens by itself** (2026-09-10).
The between-rounds scoreboard is the ritual moment of a pub quiz, and it was
doing half its job: a bare list of scores throws away the part the room reacts
to. Not "we have 14" but "we were fifth and now we're second". Every table's
row now carries how far it moved since the LAST scoreboard — ▲2 in the go
colour, ▼1 quietly (a table that slipped one place is not being told off), NEW
in blue for a table that joined mid-night, — for no change — and the slide
names the biggest climb in one line the host can read out. Nothing is shown on
the night's FIRST scoreboard: everyone would read "NEW", which is noise, not
news. The movement is FROZEN when the scoreboard opens rather than recomputed,
because scores do not change while the slide is held and a chip that flickers
is a lie. And the scoreboard opens BY ITSELF when the host crosses into a new
round — the ritual should not depend on the host remembering a button — held
until they dismiss it, exactly like the wager round's hold (A3.9). It opens on
every path into "next", including the phone remote: a host running the room
from their phone is the normal case, not the exception.

A2.14 **The joker — one round per table, named before it starts, worth double**
(2026-09-10). The oldest trick in the pub quiz, and the one decision of the night
the TABLE makes rather than the host. When the event's Joker switch is on, every
phone offers "Your joker" with the rounds still ahead (never the one in play,
never the wager round — a table already stakes its own points there); the pick
can move until that round's first question goes out, when the host locks it and
the big screen says who played ("Jokers played: Corner, The Bar" under the round
line — a switch, A8.7, silent when nobody did). In that round every point the
table scores counts double — and so does the penalty under negative marking,
because a joker is a bet. A paper table has no phone, so the host plays its joker
from the cockpit (the row's menu) and its ± marks double in that round. The
cockpit badges every table's joker ("JOKER · R3", coral while it is the round in
play) so the host can answer "did we play ours?" without asking. The pick rides
its own node (`jokers/{uid}`, the table's like its answers); the rounds on offer
ride `pub.jokerRounds`, absent once none are left so an older phone never sees
it. A table with several phones (G7) plays one joker, whichever phone names it.

A2.13 **A night the app died in the middle of can be picked back up** (2026-09-10).
The room survives a host crash — the phones' scores live in `live/{code}/scores`
and the joiners are still sitting there — but everything the HOST held died
with the app: where in the night they were, the paper teams and their scores,
the names they hid from the big screen, the manual adjustments, the answer
sheet. A host standing in front of sixty tables cannot reconstruct that, so the
cockpit writes a recoverable snapshot on every move it makes (next, reveal, a
paper team, a hidden name) and the Live landing offers it back: "A night is
still going — <event>, question 4 of 12, room AB12 · Pick it back up /
Discard". Picking it up re-opens the SAME room code (the phones never left),
keeps the wire's scoreboard and the host's renames instead of wiping them the
way a fresh night must (F-006/F-008), and puts the host back on the question
they were on. A night that ends properly clears the snapshot, and one older than
six hours is not offered — that is last week's, and its room has long left.
The cost of a crash is at most the answers to the question that was open.

A2.12 **The night is kept** (2026-09-10). A night used to exist only while it
was happening: close the wrap and the final standings, the answer sheet and the
A3.11 report were gone. A pub host runs the same room every week and is asked
"who won last time?" — so every finished night is archived on the machine that
ran it (no backend, nothing leaves the host). "Nights you've run" sits under the
events in the Live sidebar, because an event is a plan and a night is a thing
that happened. Each night keeps its date, venue, final standings and answer
sheet; the report is RECOMPUTED from that sheet rather than stored, so an
archived night and a live one can never disagree. From a night: print the
results, export the answer sheet again, or forget it. Capped at 20 nights and
600 sheet rows — an unbounded archive is a slow leak, not a feature.

A2.12a **Nobody wins a night nobody scored.** A night the host never revealed
pays no one; crowning whoever sorted first ("Table 2 won with 0") is a lie the
host has to explain to the room. The card reads "2 teams · nobody scored" and no
crown is drawn, on the wrap and in the archive.

A2.11 **A round can be worth more** (2026-09-10). The classic "double points
round": the builder's round bar gains a Points menu (the night's setting, 2, 3,
5 or 10 a question) beside the Timer. A correct answer is worth the question's
own override (A2.8), else the round's value, else the night's setting. The
cockpit says "3 pts a question this round", the projector's round line adds
"· 3 PTS A QUESTION", and the wire carries `pub.points` so every phone can show
what a question is worth (joiners' display is a follow-up). In the event file as
`rounds[i].points`, index-parallel to the round like `timerSeconds`.

A2.10 **A question can be a poll** (2026-09-09). Not every question has a
right answer: "what should the kitchen make next week", "which round did you
enjoy most", the ice-breaker at the top of the night. From the question's
menu, "Make this a poll (no right answer)" on any choice question. The room
votes as usual; the projector shows the tally with no bar lit as right and no
answer capsule; nobody scores (the answer sheet still records the votes,
answer "(poll)"); every joiner is told "Thanks for voting — the room's pick
is on the big screen" instead of a verdict. On the wire it is `pub.poll`,
with no `answerIndex`/`answer` on reveal (LIVE-ROOM-CONTRACT). Stored
index-parallel like the overrides (LIVE-EVENT-FILE §2.6). A poll is a
conversation the host starts, not a question the room gets wrong.

## §A3 — The host cockpit (the emcee's live control — our differentiators)

A3.1 **Host-paced by default; reveal-on-command.** The host advances
questions and triggers the answer/score reveal ("dramatic pause") — never
an auto-timer that outruns the room. An optional per-question timer is a
host choice, not the default.

A3.2 **Manual score override is first-class** (the #1 field gap — almost
nobody ships it). The host can adjust any team's score on any question at
any time, with a visible audit of the change. This is the referee model:
the host is the authority, not the algorithm.

A3.3 **Free-text answers get a review lane with spelling leniency.** Typed
answers are grouped (identical → one row) and the host one-taps
mark-correct/incorrect; near-misses are surfaced for a judgment call. Auto-
matching (alias-based, reusing the corpus's accepted-answer sets) proposes,
the host disposes. **A ruling is for the room, not for one table** (2026-09-09):
the accept control is a split button — accept THIS team, or "Accept “<typed>”
from everyone", which adds the spelling to the question's accepted list (every
row that typed it turns ✓ and stays that way; a saved pack carries it) and pays
each team the scorer had refused for it exactly once (team-deduped like the
reveal scorer). A row the host accepted by hand reads "Accepted" and never
offers the button again.

A3.4 **Live answer tally.** The host sees submissions arrive in real time
(counts per option, who's answered) before revealing.

A3.5 **A built-in tie-break engine** (the field punts this). On a tie, the
host triggers a Nearest-Wins numeric prompt (or sudden-death question)
resolved live; the engine breaks the tie and updates standings. Both hosts
(2026-09-09): the Windows tie-break dialog gained the numeric engine the Mac
had — "Closest number" (the answer, each tied team's guess, nearest takes +1;
ties on distance resolve by name, so the result is the same on both stacks)
beside "Brains-only".

A3.6 **The question on screen can be fixed without leaving the night**
(2026-09-09). A typo the room is reading, a wrong option, a missing accepted
spelling, a clip that should have been attached: "Edit question" on the
cockpit's question card (and Show → Edit This Question…, ⌘E) opens the SAME
editor the builder uses on the night's own copy of the question. Save
republishes at once — every phone and the projector show the change — the
display shuffles are redone only when the shuffled content changed (a typo fix
never re-deals an ordering the room is halfway through), and a clip change
re-offers the media (Decision 060). Print/export carry the fix. Not on a board
slide (there is no current question to edit).

A3.7 **The wrap teaches** (2026-09-09). When a night ends, every joiner's
wrap carries the learning payoff, not just a number: "Tough ones you nailed"
(the hard questions the host credited, with "How did you know that? · Share")
and "Tidbits to remember" (the answer, the story and the Wikipedia source for
what the table did not get). The host publishes the answer as a line and the
difficulty on every reveal (LIVE-ROOM-CONTRACT); a joiner decides "nailed"
from its own score, never by re-scoring. The wrap is STICKY: the host tears
the room down when the cockpit closes, and a wrap keyed on the live frames
alone vanished seconds after it was read — that was every Apple joiner of a
Mac-hosted night, which had also never learned the night ended because the
cockpit republished the last reveal instead of an ended frame.

A3.8 **The night keeps its answer sheet** (2026-09-09). The room only ever
holds the current question's answers, so the host keeps one record per
revealed question — every team's submission as text, for every format, and
what the scorer paid it, counted as it is paid (a score read back from the
room after the loop lags the write). "Export Answer Sheet as CSV…" (Show
menu; the cockpit's export menu) writes it long-format beside the standings
export: round, question, prompt, answer, team, submitted, points. A league,
a venue that wants to see which questions a room found hard, or a host who
wants to check a dispute after the night, all read the same file.

A3.9 **A wager round opens on the standings** (2026-09-09). A table stakes
knowing where it stands: when Next lands on the first question of a wager
round, the big screen holds the standings ("SCORES AFTER ROUND N" — the round
whose scores they are, not the one about to start) and the cockpit says why;
the host hides them when the tables are ready. Same on Windows (3.65).

A3.10 **The music bed ducks under a clip** (2026-09-09; punch list 14). While
a question clip (audio or video) plays, the looping bed drops to a quarter of
its level and comes back the moment the clip ends, pauses or is stopped — the
host never reaches for the slider mid-show. The cockpit says "ducked" beside
the bed while it is. Same on Windows through LibVLC's Playing / EndReached
(3.66).

A3.11 **The night reads itself back** (2026-09-09; punch list 15). From the
answer sheet the host already keeps (A3.8), with no backend and nothing
leaving the machine: the share of answers right, the share of tables
answering, the hardest and easiest questions (with the answer, so the host
can read them out), and each round's accuracy. On the final standings and on
the printed results; Windows has it as a Night report dialog and in its
printed standings. A poll is not a question anyone got wrong, so polls are
left out. **Found on the way:** the Mac's final standings listed paper teams
only — a night of phones ended on "No teams were scored" — they now list
phones and paper together like the projector and the CSV always did.

A3.12 **Rename a team mid-night** (2026-09-09). A typo'd name used to be stuck
on the projector all night — the host could hide, remove or merge a team, never
fix its name. Each joined row has a pencil (and a context-menu "Rename team…"):
an alert with the name, and the new name shows on the big screen, the standings,
the answer sheet and every export for the rest of the night. It lives at
`live/{code}/meta/names/{uid}` — under `meta`, which the deployed rules already
hand the host, so no rules ship was needed — and the table's phone keeps what it
typed (its own `teams/{uid}` is untouched; the host's copy is laid over it).
Windows has the same verb as a Rename button on the row. Joined rows also let a
name wrap to two lines, so "The Quizzards" no longer reads "The Qui…".

A3.14 **The break is announced to the room, not just the screen** (2026-09-10).
Every pub night has an interval. Holding the show used to change the projector
only: the phones kept the last question up, so a table that stepped outside came
back and answered it late. Now a break is a state of the ROOM — the big screen
says it, and every joined phone REPLACES the question with the same words. The
Hold button's menu promises a return ("Back in 10 minutes"), which counts down in
whole minutes rounded UP (a host who said ten is never contradicted a second
later), with the clock time under it because that is what a room acts on.
Resuming clears the promise; a stale "back at 9:15" is worse than none. The
countdown text is one pure function shared by the projector, the cockpit and all
five joiners, so a break can never be announced two different ways.

A3.13 **A key fixed after reveal re-scores the room** (2026-09-10). A3.6 let the
host fix the question on screen; if the fix came after the reveal, the teams
paid under the wrong key kept their points and the teams who were right got
nothing. Now, when the editor's Save changes what the scorer reads (the answer,
the option set, the accepted spellings, the target number, the order, the
pairing) on a revealed question, the cockpit takes back what that question paid
(from the answer sheet, so a wager stake reverses as a stake), scores it again
under the fixed key, and says what it did: "Key fixed — re-scored, 2 teams
changed" (or "nobody's score changed"). A typo fix in the prompt or the story
never re-scores. The answer sheet keeps only the corrected record; hand
"Accepted" rulings made against the old key are cleared with it. Windows does
the same from its editor.

## §A4 — Player join & teams (serverless)

A4.1 **Teams, not solo, are the unit.** Several phones join one team; the
team name shows on the big screen. Join via **QR + short code** to a web
page (zero-install) over the local network; **native-Tidbits-app join is
Phase B** (the moat — deep-link the existing apps). No player app is ever
required.

A4.2 **Reconnect is designed in** (a field weak spot): a dropped phone
rejoins its team by code without losing the team's score.

A4.3 **Player transport reuses the existing serverless stack** (the
Trivia Night mDNS+TCP / Firebase islands) — no new backend (A0.2).

## §A5 — Reliability & integrity (Mac-native strengths — lean in)

A5.1 **Offline-capable.** The event runs on the local network with no
internet dependency; the Mac holds the authoritative event state.

A5.2 **Printable fallback.** Every event exports **printable answer
sheets + a question pack** (the Wi-Fi-dies contingency the field ignores) —
a native `NSPrintOperation`/PDF path.

A5.3 **Cheating deterrence (Phase B):** fast answer-lock windows, a
tab-switch/focus signal from the join page, and a brains-only tie-break —
addressing the #1 host complaint. Never claim more deterrence than shipped.

## §A6 — Out of scope for Tidbits Live v1 (deferred, with reason)

Cross-venue / season leaderboards & venue lead-capture (need a backend,
A0.2); game-show "show mode" boards (Phase C, A0.3); sponsor-ad monetization
& prize/coupon fulfillment (Phase C — decide the monetization stance first);
stream-out to Twitch/YouTube. Each is a `PARITY.md`/backlog row with its
reason, never silently attempted.

## §A7 — Implementation status (2026-07-03)

**Shipped + build-verified** (the MVP, paper-style + the differentiators):
event builder (§A2), host cockpit with reveal-on-command pacing + **manual
score override** + points-per-correct (§A3.1-3.2), the **tie-break engine**
(§A3.5, numeric closest-wins), the **big-screen projector window** (§A1.1/A1.2,
two-window session sharing), **offline** hosting + **printable** question
pack / answer sheet / results PDFs (§A5.1-5.2), and **venue branding** on the
big screen + printed sheets.

**Deferred (need capabilities not available to verify: a serverless
transport + 2-device testing), tracked — not dropped:** networked team JOIN
(QR/web phone submission, §A4.1) + reconnect (§A4.2); the formats that depend
on it — **fastest-finger speed scoring**, **audio round** (also needs audio
content the corpus lacks), **poll/majority**; **cheating deterrence** (§A5.3,
needs the join page's focus signal). These are the same networked gate as the
parity Trivia-Night host/join and online Quick Match. Free-text review (§A3.3)
also lands with networked join (paper mode has no typed answers to review).

## §A8 — The SHOW system (big-screen presentation, 2026-07-03 upgrade)

The projector is a **show**, not a slide. The single design goal (owner): the most
incredible bar-trivia big screen in the world. Binding rules:

- **A8.1 — The reveal is theatre.** When the host reveals, the correct answer
  arrives with a dramatic beat: a scale-in + glow, the correct MCQ option lights
  and the rest dim, a short pause before the leaderboard reacts. Never a plain
  text swap.
- **A8.2 — The leaderboard is alive.** Team rows **animate to their new rank** when
  scores change (spring reorder, keyed by team id) — the "climb" is the drama.
  A team that jumps ranks is briefly highlighted.
- **A8.3 — Rounds are announced.** A new round opens with a full-screen round-intro
  card ("ROUND 2 · HISTORY · 6 questions"), then transitions into Q1. Questions
  cross-fade/slide, never hard-cut.
- **A8.4 — The finish is a celebration.** Final standings animate in; the winner
  gets a celebratory moment (confetti/crown flourish) sized for ten feet.
- **A8.5 — Motion is ten-foot + accessible.** Timings are readable across a loud
  room (nothing under ~0.4s, holds of ~1–2s on key beats). **Every animation gates
  on `accessibilityReduceMotion`** — reduced motion falls back to instant/opacity.
- **A8.6 — One show system, reused.** The reveal/leaderboard/round-intro/celebration
  components are shared by the big screen AND (scaled down) the cockpit preview, and
  every new format (speed podium, poll bars) plugs into them — never a bespoke look.
- **A8.7 — The host decides what the room sees.** Every element of the live
  slide except the question and its answer is a switch in the cockpit's
  **Big screen** menu: event name & venue, round line, countdown, format &
  difficulty, question picture, live vote bars, "Answer on your phones", the
  story on reveal, the team strip, the scan-to-join panel, the sponsor footer.
  A room that only needs the question gets only the question. Switches
  PERSIST (a host sets a venue up once); a hidden element contributes no
  space, so the rest of the slide re-centres and the clearances the join panel
  demands go with it. (Owner, 2026-09-06: "so busy with words that are
  unnecessary … turn off each element of the projection as needed.")
- **A8.8 — What the room hears, the phones can hear.** A clip attached to a
  question is OFFERED to every joiner (Decision 060): by link when it has
  one, otherwise as a once-written room node under the 3 MB cap. It is an
  offer, never a forced autoplay — phones are in pockets and a bar is loud,
  and forty phones starting a song a beat apart is not a feature — so nothing
  plays until the player taps. The host's Play readies the clip on every phone
  (the tap is instant) and positions it where the room is, so a late tap joins
  the song mid-way. The cockpit tells the host, under the Play button, whether
  the phones have it ("On phones too · 1.2 MB", "On phones by link", or why
  not). A clip that cannot go to phones is never silent: the line says so,
  and the PA carries it as before. (Owner, 2026-09-09: "video questions or
  other media types that get broadcast even on the web app.")
- **A8.9 — The slide adapts; nothing is ever laid over anything.** Every
  element of the live slide lives IN the layout flow: a hidden element takes
  no space, a visible one gets measured space, and the whole composition is
  authored once on a 1280x720 design canvas that scales to the window
  (`ProjectorCanvas`). The middle column — chrome, prompt, picture or video,
  votes or answer, story — is fitted to whatever height the header and the
  bottom band left (`FitToHeight`), so a long prompt, a picture and three
  lines of story shrink TOGETHER rather than one landing on another. Team
  standings are a one-row STRIP of chips and the join card is a horizontal
  band; both sit in a bottom row, never over the question. No overlay with a
  clearance constant, no fixed band height. Verified by rendering every state
  x both sizes x elements all-on and all-off (`TIDBITS_PROJECTOR_SNAPSHOT`)
  before any change ships. (Owner, 2026-09-09: "literally everything overlaps
  on the projector … the projector graphics would adapt based upon which of
  the features you have turned on (wrapping or re-sizing, etc.)".)
- **A8.10 — The projector goes full screen.** Full screen is a first-class
  control: the cockpit's Screen menu offers "Full screen" and "Full screen on
  <display>" for every attached display, and a double-click on the slide
  toggles it. The Windows projector carries the same two controls (F11 + the
  cockpit button, WINDOWS-DESIGN). (Owner, 2026-09-09: "the projector/display
  window should be capable of going full screen on both windows and mac.")

---

# PART B — The parity face (Play / Records / Create / everything iOS+tvOS)

*The native-Mac face on the shared Core — pointer+keyboard+menu idioms, NOT
the iOS app resized. Build this shell + core screens first (Decision 043).*

## §0 — Foundation (DONE 2026-07-03)

0.1 **The UIKit compile blocker is guarded.** `GameCenterManager` wrapped
every UIKit presentation seam (`UIApplication`/`UIViewController`/`.present`)
in `#if canImport(UIKit)`; GameKit auth/submit/report stay cross-platform.
The macOS Game Center dashboard (via `GKDialogController`) is a tracked
parity stub. `Core/Services/Haptics.swift` was already guarded — the shape
to follow for any future UIKit-touching Core symbol.

0.2 **`Core/Design/Design.swift` is fully portable** — pure SwiftUI,
no UIKit/AppKit. macOS shares `Tidbits.Palette`, `TypeRamp`, `Metric`,
`chunkyCard`, and `ChunkyButtonStyle` verbatim (§5). No separate Mac
palette.

0.3 **Build the Mac destination as part of "done"** whenever a shared
Core file changes — a green iOS build is not proof the Mac slice compiles
(the phantom-error trap, `macos-platform-patterns`).

## §1 — Principles

1.1 **Mac-native, not iOS-resized.** Sidebar navigation, menu-bar
commands, keyboard shortcuts, resizable multi-window. Reuse Core (the
game engine, `AppStore`, `RecordsStore`, the corpus, sync); rebuild only
the shell.

1.2 **Same verb, Mac idiom.** The three verbs (Play / Records / Create)
match the siblings; the expression is a `NavigationSplitView` sidebar +
a single detail column, `.commands`, and pointer/keyboard affordances.

1.3 **Density from removing chrome** (`mobile-first-density-design`) — a
resizable window tempts sprawl; resist it. The Records dashboard rule
(§4) is binding on macOS too.

1.4 **One shared data plane + sync island.** Same corpus, same App Group
models, same CloudKit private DB (`per-ecosystem-sync-islands`).

## §2 — Scene graph & navigation (binding)

2.1 **Shell = `NavigationSplitView`**, a sidebar `Section` enum
(`SidebarSection`: play · records · create, already stubbed
`ContentView_macOS.swift:64`) feeding ONE `NavigationPath` into a single
detail column — **NOT** the iOS per-tab stack. A new sidebar row amends
this rule.

2.2 **Settings rides the app menu (`⌘,`), never a sidebar row**
(`ContentView_macOS.swift:61` comment). Menu-bar `.commands` are
first-class: `⌘N` starts a new game, `⌘,` opens Settings. Declare them in
the App scene (not yet present — `App/TidbitsTriviaApp.swift` has no
`.commands`).

2.3 **Deep links (`.onOpenURL` + Handoff) resolve into the detail
column** via the shared inbox — never mutate the sidebar selection from
outside the view tree.

2.4 **`minWidth`/`minHeight` on the main window** so the sidebar +
detail never collapse into an unusable strip.

## §B2 — The menu bar (binding, and the definition of desktop-class)

Owner, 2026-09-08: *"within the MacOS native app, nearly everything in the app
should be accessible via menus and hardly anything is. That is the design for
desktop-class apps and it should be so for ours as well."*

B2.1 **Every command reachable by clicking is ALSO reachable from the menu
bar.** If a button exists on a surface and the menu bar cannot invoke it, one of
the two is wrong. This is the test a reviewer runs: open every menu, and every
button on the frontmost surface should be findable there.

B2.2 **The menu set.** Tidbits, File, Edit, Event, Show, Window, Help.
- **File** — New Quick Play (⌘N), New Event (⇧⌘N), Open Event…​ (⌘O), Save Event
  (⌘S), Import ▸, Export ▸, Print Question Sheet (⌘P), Close (⌘W).
- **Event** (builder) — Add Round (⌘R), Add Question (⌘⇧A), Add from Bank, Add
  from Library…, Duplicate, Delete Round, Move Round Up/Down (⌘⌥↑/↓), Host Live
  (⌘↩).
- **Show** (cockpit + projector) — Reveal Answer (Space), Lock Answers (⌘L),
  Skip (⌘→), Previous (⌘←), Add 30s / 15s, Clear Timer, Open Projector (⌘⇧P),
  and one toggle per projector element (the §A8.7 switches), plus Scores,
  Fanfare, Tick, Time!.
- **Window** — the standard set plus the projector.

B2.3 **The menu is driven by `@FocusedValue`, never by a global.** A command is
published by the surface that owns it (`.focusedSceneValue`); the menu item is
`.disabled` when no surface publishes it. That is what makes a greyed-out menu
item mean something.

B2.4 **A keyboard shortcut is part of the command, not decoration.** Anything a
host reaches for mid-night — reveal, lock, skip, timer — gets a shortcut, and the
shortcut is shown on the button's `.help()` so it is discoverable from the
surface too.

B2.5 **A menu-only command is a design smell.** Menus mirror the surface; they
are not a hiding place for features that never earned a control.

B2.6 **Gate the CHILDREN, not just the `Menu`.** Measured 2026-09-08: `.disabled`
on a `Menu` leaves its parent item enabled while any child is enabled, so "Big
Screen Shows" and "Play Sound" read as live with no night running. Disable every
child as well. Note that an item owning a submenu still reports `enabled = true`
to the accessibility API even when all of its children are disabled — that is
AppKit's own behaviour for submenu items, the command genuinely cannot fire, and
it is not worth fighting. Verify a submenu by measuring its CHILDREN.

B2.7 **Prove a menu item DOES the thing.** "Enabled" is not "works". The check
that counts is invoking the item from the menu bar and observing the surface
change — `click menu item "Reveal Answer" of menu 1 of menu bar item "Show"` and
then re-shooting the cockpit.

## §3 — The game surface (the "player" analog, binding)

3.1 **A game in progress REPLACES the window root** — never an
`.overlay`/`.fullScreenCover` on the split view. An overlay leaves the
split view owning the window toolbar, so its sidebar toggle and the prior
view's title bleed through over the game. As root, the game's own close
button is the only chrome. (The iOS game-cover pattern maps to "swap the
window root" on Mac; `macos-platform-patterns`.)

3.2 **One `GameEngine`, one game surface** for all 17 modes, reused from
Core. Input is pointer + keyboard (number keys pick MCQ options, Return
submits, Esc closes) — the Mac idiom of the same verbs, not touch.

3.3 **Relaxed timer** (Decision 065, iOS-DESIGN §14.9): a `Toggle` under
Settings > Gameplay, off by default. It doubles solo per-question clocks only;
CPU matches, the Daily, Time Attack and Tidbits Live (including its solo
preview) keep theirs, and the extra time never adds points.

## §4 — Records (binding)

4.1 **Records is a dashboard, not a ledger** — build it to iOS-DESIGN
§5.3–5.6 from day one (don't port the iOS/Android inline-dump bug to a
new platform). Fixed order: streak → lifetime row → recent games
(bounded, 3 + "See all") → Your knowledge → calibration → personal bests
→ facts to review. Drill-ins are sheets or detail-column pushes; the
"See all" full history is a light `Table`/list, never a wall of chunky
cards.

4.2 **A wide window shows more columns, not longer rows.** Use the extra
width for a two-column dashboard (summary + selected detail) before ever
lengthening a single scroll — a resizable window is the affordance the
phone lacks.

## §5 — Look (binding)

5.1 **Shares `Tidbits.Palette` + `chunkyCard`** verbatim (§0.2) — the
sticker-book identity, same as iOS/web (NOT dark-first like tvOS), in BOTH
appearances (Decision 064, docs/DARK-MODE-DESIGN.md Direction A). Settings >
Appearance (System / Light / Dark) sets `NSApp.appearance`; the Settings scene
needs nothing of its own. The old `.preferredColorScheme(.light)` pins are gone
(the `macos-light-appearance-pin` memory is superseded). The projector window
is the exception: it wears the HOST's Big Screen Theme (Light / Dark, default
Dark, in the cockpit's Big Screen menu and the menu bar's Big Screen Shows),
because the room decides, not the laptop. Deliberately dark projector slides
(the category board, the round intro) use `Palette.inkFixed`, never `ink`.
`chunkyCard` reserves its own shadow gutter (iOS-DESIGN §7.1) — the same
rule holds; never hand-add shadow padding at a call site.

5.2 **Any hero/banner is full-width, aspect-*fit*, with NO `maxHeight`
cap** (the fill-image trap): a fixed height crops as the window widens; a
`maxHeight` cap insets it. Art rides `.background`/`.overlay` +
`.clipped()`, never a fill-image child in a `maxWidth: .infinity` frame
(`macos-platform-patterns`).

5.3 **Category/round art routes through one `ImagePipeline`** (decoded
`NSCache` + a capped `URLSession`), never bare `AsyncImage`; decode
non-RGB → sRGB once (`Image(nsImage:)`'s Metal path renders grayscale as
a white box). Only relevant once picture-round art shows on Mac.

5.4 **Six type levels from `Tidbits.TypeRamp`; brand vs semantic split
absolute** — same as iOS-DESIGN §8–§9. **The Mac ramp stays at its fixed
sizes** (2026-12-12): iOS-DESIGN §14 moved the iOS ramp onto system text
styles for Dynamic Type, but the Mac's text styles are far smaller (body is
13pt), so the shared ramp keeps 34/22/18/17/13/15 behind `#if os(iOS)`, and
`.scaledFont(...)` returns its fixed size here. The Mac's answer to "make the
text bigger" is the window and the projector's own controls, not a ramp change.

5.5 **Replace any Combine `Timer.publish` with `.task(id:)` loops** in
views (a Combine timer into a `@MainActor` closure can fault into a
torn-down view on macOS; `macos-platform-patterns`).

5.6 **R-MAC-CTL-1 — the Tidbits design language applies to EVERY surface,
Tidbits Live included.** Cream ground, `chunkyCard` panels, `CompactButtonStyle`
controls, the six pops, real coloured iconography, and the `TypeRamp`. There is
no "work surface" exemption. The builder and the cockpit are Tidbits screens and
must look like Tidbits screens.

**Why (and the correction):** an earlier reading of the owner's 2026-09-01
directive — *"there are lots of text and buttons that look foreign within the
MacOS and Windows platforms. They should be natively designed and polished"* and
*"The consistency of font, button, and drop down menu styles on the mac app is
incredibly haphazard… It looks like each item was designed independently of one
another"* — turned it into "Live uses stock AppKit controls." That was backwards.
Owner, 2026-09-08: *"We were trying to ban the plain looking text controls and
not the chunky good looking design elements."* The thing that looked foreign was
the UNDESIGNED control — a bare text button, a default 13pt glyph, an unstyled
form row — not the sticker language. Following the inverted rule produced exactly
what it was meant to prevent: *"a mix of default icons without any design, text
buttons, and hardly any design sensibility at all… screens that seem to simply be
lists of features and things you can do."*

**How to apply:** style every control the host touches. A command is a
`CompactButtonStyle` button (`prominent: true` for the one primary on the
surface); a container is a `chunkyCard`; a heading comes off the `TypeRamp`. Do
NOT ship a bare `Button("Text")`, a naked `Image(systemName:)` at default weight
and colour, or a `LabeledContent` row with a hairline `TextField`.

5.7 **R-MAC-CTL-2 — designed does not mean un-native. Keep the behaviours,
style the pixels.** The legitimate half of the old rule: a Mac control owes the
user hover feedback, a focus ring, keyboard activation, and an Accessibility
trait. Those come from building on a real `Button` / `Toggle` / `Picker` and
restyling it — never from drawing a tappable rectangle.

- Every command is a real `Button` with a `ButtonStyle`, so `.keyboardShortcut`,
  `.disabled`, focus and VoiceOver all keep working.
- `CompactButtonStyle` carries a hover state; a Mac control that does not respond
  to the pointer reads as a picture of a button.
- Menus are real `Menu`/`Picker`, not a button that opens a custom popover.
- Every icon-only control gets `.help()` and an accessibility label.
- **Every command in Live is ALSO a menu item** (§B2) — that is what makes it a
  desktop-class app, and it is not optional.

**Composition — the part the old rule left out entirely, which is why the screen
became a feature list.**

- **Proportion.** A field is as wide as its content deserves: a name field is
  ~320pt, not the full window. Editors cap their column (~720pt) and centre it.
- **Hierarchy.** Every screen has ONE L1 title, L2 section headers, and grouped
  cards. A flat stack of equal-weight rows is the defect.
- **Iconography.** Round formats, media, and state carry a coloured symbol in a
  filled circle — the same vocabulary Play uses. Never a default-weight glyph.
- **One primary.** Exactly one `prominent` control per surface (R-HOME-1's rule,
  applied to every screen).
- **Density comes from removing chrome**, not from shrinking type. The cockpit is
  read at arm's length in a dark room: nothing operational below L5.

## §A0.4 — Trivia Night and Tidbits Live are TWO PRODUCTS (binding)

Owner directive, 2026-09-01: *"Trivia Night is for everyone, Tidbits Live is for
hosting pub trivia… I also notice that you have to join a trivia night from the
Tidbits Live page on the macOS app, which is also confusing the two features."*

They share a backend (`live/{code}`) and that is exactly why they blur. They are
not the same product and must never be presented as one.

| | **Trivia Night** | **Tidbits Live** |
|---|---|---|
| Who | everyone | a host running an event |
| Host from | ANY device — phone, tablet, TV, Mac, PC | a desktop only (Mac or PC) |
| What it is | a night of trivia with friends, in the room or across the country | the emcee rig: event builder, cockpit, projector, teams, scoring, printables |
| Lives on | **Play** — it is a way to play | its own **top-level section** — it is a tool |
| Prepared? | no, start it now | yes, an event is authored ahead |

A0.4.1 **JOINING is always Trivia Night, never Tidbits Live.** A player with a
code is joining a night; that they might be joining a night a Live host opened
is an implementation detail they never see. The join affordance belongs on
**Play**, beside the other ways to play — putting it on the Tidbits Live page
told every Mac user those are the same feature. **And it is the SECOND thing on
Play (R-JOIN-1, iOS-DESIGN §5.1b): a full-width teal "JOIN A GAME" card under
Surprise/Customize**, not a borderless text row under the Trivia Night card. A
`…/live/{code}` link opens the join screen with the code filled in.

A0.4.2 **Tidbits Live never appears on a phone, tablet or TV** — not as a locked
row, not as an upsell. It is desktop-only because the cockpit needs a second
display, a keyboard and a pointer. A platform that cannot host it does not
mention it.

A0.4.3 **Each surface says which it is, in the user's terms.** "Host a trivia
night from any device" vs "Run pub trivia from your Mac". The reason both exist
should be legible without reading a manual, because a host choosing wrong wastes
their evening.

## §6 — Capabilities & submission (binding)

6.1 **Shared with the other Apple platforms** (one ASC record): bundle
id, CloudKit container, App Group, Associated Domains.

6.2 **App Sandbox is required for the Mac App Store**: app-sandbox +
network.client (+ any narrow scopes actually used). Hardened runtime, an
app-icon set, `PrivacyInfo.xcprivacy`.

6.3 **Submission is the cloud path plus a 3rd-Party-Mac-Installer cert**
for `.pkg` signing (`gh workflow run appstore-build.yml -f
platform=mac`). The submission tooling (`tools/submit-appstore.sh` +
`asc_profiles.py`) needs a `mac` branch (DEST `generic/platform=macOS`,
`.pkg` export) — a known gap in this scope. See
`docs/CLOUD-SUBMISSION.md`.

## §7 — Anti-patterns (never)

7.1 The iOS app resized / a per-tab stack instead of the split view
(§2.1). 7.2 A game as an overlay/cover on the split view instead of the
window root (§3.1). 7.3 Settings as a sidebar **content row** (a peer
nav destination in the List) instead of `⌘,` (§2.2) — BUT a footer
`SettingsLink` that OPENS the `⌘,` scene IS allowed and is required for
discoverability: `⌘,`-only proved undiscoverable and a user couldn't
find sign-in at all (2026-07-05). Keep Settings out of the content
hierarchy; a labeled footer affordance to reach it is correct. 7.4 An
unguarded UIKit import reaching the Mac build (§0.1). 7.5
A fill-image hero with a fixed/`maxHeight` frame (§5.2). 7.6 Bare
`AsyncImage` for picture art (§5.3). 7.7 A Records inline dump — build
the dashboard, don't port the bug (§4.1). 7.8 A second game engine
(§3.2). 7.9 Hand-added shadow padding at a `chunkyCard` call site
(§5.1). 7.10 A sticker-book button style on a Mac work surface (§5.6). 7.12 Mixing
the display ramp, sticker cards or a second accent into a work surface — one
system all the way down (§5.7).
7.11 A generated round the host cannot open and edit question-by-question
(§A2.4).

## §8 — The tests (before any surface ships)

8.1 Competent-designer test — rebuildable from a paragraph? 8.2 Mac-idiom
test — does this use pointer/keyboard/menu affordances, or is it a
resized phone screen? 8.3 Compile-everywhere test — does the Mac
destination build after this shared-Core change (§0.3)? 8.4 Parity —
`PARITY.md` updated same change set; name the sibling rule mirrored or
inverted.

---

## R-CLUB-1 — Tidbits Club has exactly one door (2026-07-29)

The app shows **at most one Club entry point, and it lives on Home**. Every Club
feature is reached from inside that door — never from Home, Records, Settings, or
anywhere else directly. Members get the Club hub; non-members get the paywall,
which is the only surface in the app allowed to make an offer.

**Why:** four Club cards on Home plus three Club "see all" rows in Records made a
mostly-FREE app read as a mostly-paywalled one (owner directive, 2026-07-29:
*"the whole point of Tidbits Trivia is that we are the world's best trivia app
with the least amount behind a paywall"*). The count of visible locks — not the
real free/paid ratio — is what a player perceives as the size of the paywall.

**How to apply:** see `docs/iOS-DESIGN.md` §5.2a–§5.2c for the full rule. The
principle is identical on every platform; only the idiom differs.

macOS idiom: one quiet `clubDoorCard` row at the end of the Play column; the
hub is a sized sheet with a Done header. Rounds still REPLACE the window root,
so the hub closes before a game or an Expedition stage launches.
