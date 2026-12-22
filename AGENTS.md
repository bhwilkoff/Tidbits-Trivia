# Tidbits Trivia: Agent Project Context

Read `docs/AGENT-RULES.md` before you change anything: it is the method every app shares, and it is edited only in the template. Claude Code loads it with this file; other agents must open it. This file holds only what is true of Tidbits Trivia.

## Why we build

Every feature in this app is built in service of human learning and
growth — not to replace thinking, but to deepen it. At each decision
point, ask: does this design invite the user to engage more fully,
think more critically, or connect more meaningfully? If a feature
makes a person more passive, reconsider it. If it opens a door to
curiosity or collaboration, prioritize it. The goal is never a slick
product — it is a tool that makes someone more human.

## What this app does

Tidbits Trivia is a trivia game built from Wikipedia: solo play, a daily
set, hosted live nights and multiplayer, for people who want to learn
something while they play.

Six native experiences, one feature set: web, iOS/iPadOS, Apple TV, Android,
macOS (the universal Apple target, Decision 042), and Windows 10/11
(Avalonia, Decision 046). Update `PARITY.md`, and `docs/WINDOWS-PARITY.md`
for Windows.

## Before you touch a platform

Read its section of `docs/AGENT-NOTES.md`: Web, Apple, Android, Windows, or
the design system. Its rules bind exactly as if they were written here. The
load-bearing ones in a line: never `buttonStyle(.plain)` on tvOS; tvOS writes only to Caches, tmp, and
App Group containers; Core never imports per-platform UI; every Worker or
Storage call refreshes the JWT first; Android is Compose-only with
Material components first; Windows is Avalonia with the headless-PNG
harness gated on `windows-latest`; no third-party Swift packages; version
bumps on every ship, from `AppVersion.xcconfig`.

Quote a rule number from the binding design doc before any UI work:
`docs/iOS-DESIGN.md`, `docs/WEB-DESIGN.md`, `docs/tvOS-DESIGN.md`,
`docs/ANDROID-DESIGN.md`, `docs/macOS-DESIGN.md`, `docs/WINDOWS-DESIGN.md`,
and `docs/DARK-MODE-DESIGN.md` for color.

## Shipping and testing

- Apple: `docs/APPLE-SUBMISSION-CLI.md` first, then
  `docs/CLOUD-SUBMISSION.md`. Play: `tools/submit-play.sh`. Microsoft Store:
  `docs/WINDOWS-STORE-SUBMISSION.md`.
- Real devices: `python3 tools/qa_suite.py`. Read `docs/DEVICE-QA-SUITE.md`
  before changing a harness or a scenario. Android needs the **debug** APK:
  against a release build every scenario lands on Home and passes.

## Current state

`SCRATCHPAD.md`: active milestone and open questions. `DECISIONS.md`:
architecture decisions. `docs/OWNER-PLAYBOOK.md`: every step that waits on
the owner. This file stays under 8,000 bytes and repeats nothing from `docs/AGENT-RULES.md` (`tools/test_agent_rules.py`).
