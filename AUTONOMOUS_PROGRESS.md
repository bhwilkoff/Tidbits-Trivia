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
- [doing] Dark mode design pass (after Apple type, before the other platforms). Owner:
      "We would actually have to design for dark mode. I'm fine if we do a full
      design pass with full research for how to implement it successfully given
      our aesthetic in the app." Research, tokens, rendered mockups on all six
      platforms; the owner sees them before it is built.
- [ ] Android: large-screen adaptive layouts, font scale (141 fixed heights)
- [ ] Web: rem type so browser text size works, wide layout
- [ ] Windows: honor Text size, resize behavior
- [ ] Verify each on real hardware / CI, then report owner decisions
