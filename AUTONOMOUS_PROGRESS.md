# Duo readiness loop (started 2026-12-12)

Owner: "make sure that we have updated it for both our most modern ways of
building, code checks/processes, and especially for iPhone Duo Support ...
create an autonomous loop to make sure you have fully researched,
implemented, and tested the updates before we push to the stores."

## Steps
1. [done] Research sibling apps (Duo) and template (process gaps)
2. [done] Warnings on iOS/tvOS/macOS (GKChallenge listener left on purpose)
3. [done] CI on xcode-27, skills synced, Play package default, Messages privacy manifest
4. [doing] Duo design rules (iOS-DESIGN) and layouts
5. [ ] Review, build three Apple slices, CI green
6. [ ] Real-device pass on iPad Pro 12.9 (regular width) and iPhone 12 (compact)
7. [ ] Version bump, store build with submit off, TestFlight
8. [ ] Owner's Duo test (tonight)
9. [ ] Submit to stores (after the owner's Duo test)

## Later, not in this release
- Play foldable screenshots and large-screen tier: April 2027
- Duo App Store screenshots (Asset Library API): April 2027
- Android targetSdk 37: August 2027
