---
name: zoom-apps
description: "Use when building, testing, or shipping a Zoom App (the Zoom Apps SDK: an embedded web page in a meeting's right panel, Collaborate, Guest Mode) or any web app meant to run inside a Zoom meeting, including the Zoom App Marketplace (Request to Share, Technical Design, the domain allow list, the EU fields). Carries what was MEASURED in real meetings on a free Basic account, not what the docs imply: Home URL needs four security headers that static hosting cannot send (a free Worker adds them), two layers block resources (the Marketplace allow list and your own CSP), Production refuses public CDNs and raw-file hosts so libraries are self-hosted as free static assets, Guest Mode gates learners who have not added the app, Zoom has native breakout rooms Meet lacks, the embedded browser refuses the clipboard, windows, and downloads, the room code comes from the meeting UUID, the Request to Share button submits at once, and the test harness quirks (menus close when a screenshot hides other apps, the first click is swallowed). Pairs with google-meet-addon, live-learning-sessions, and store-submission-playbook."
---

# Zoom apps

A Zoom App is a web page Zoom loads in its own embedded browser inside a
meeting, using the Apps SDK (`@zoom/appssdk`, 0.16.x in December 2026). One
live-session platform ran on it from December 10, 2026 (the same web build
that runs in Meet), and took it through Request to Share on December 12. Every
rule here was paid for by something that passed a test and then failed in a
real meeting, or in review. Platform page: `docs/platforms/zoom.md`; shipping:
`docs/store/ZOOM-MARKETPLACE.md`; sibling: `google-meet-addon`.

## Words: use Zoom's, never Meet's

Zoom's meeting window is "single window with tabs" plus a **right panel** (the
Apps panel). The right panel is the only place every client runs an app; the
**meeting tab** ("main meeting window", Collaborate, expand, pop-out) is
desktop-only and host-only. Say "meeting", "Apps", "Share", "panel". Never
"main stage", "side panel", "activity", or "call" in Zoom's interface. Swap
whole sentences that name the other platform through one table gated on the
page address (`in=zoom`), never the single word (it is also ordinary English),
and add a scan test that no Zoom-reachable string names Meet, with a negative
control and a control that a leader's own text is untouched.

## How apps present to everyone

Established apps (polling, quiz, whiteboard products) show the presenter's
view as shared video (Share, or Collaborate's fallback) and let each person
respond in their own panel, synced by the vendor's backend. Do not invent a
new mechanism. Zoom's own Share is how a person shows a screen; do not build a
capture path.

## The Home URL and the Worker

| Fact (measured) | So |
|---|---|
| Zoom refuses a Home URL response without four headers: Strict-Transport-Security, X-Content-Type-Options, Content-Security-Policy, Referrer-Policy. Static hosting cannot set headers. | A free Cloudflare Worker fetches each page from the site and adds them. GET and HEAD only; it stores nothing. |
| The embedded browser kept a page about ten minutes. | The Worker sends `Cache-Control: no-store` on HTML and drops `X-Frame-Options`. |
| Two layers block a resource, and it must pass both: the Marketplace **Domain Allow List** (a host off it is refused, "could not load all of its parts") and the Worker's CSP. | Add a test that every outside script, style, and font host a Zoom page loads is in the Worker's policy. |
| Production review refuses hosts that "permit serving user-generated content" (public CDNs, raw-file hosts) and "invalid SSL", with no reason box and no save. | Self-host pinned library files on the Worker as static assets, rewrite CDN URLs to them for Zoom only, and keep the site and Meet on the CDN. Never proxy a stranger's repository through your origin: that runs their code same-origin. Free-plan numbers: `docs/store/ZOOM-MARKETPLACE.md`. |
| The Development app has its own allow list; the one built first omitted the flagged hosts. | A real Development meeting is the true test of self-hosted libraries. |
| Static-asset requests are free, but dynamic Worker requests are 100,000 a day for the whole account. | Keep the libraries static; count your pages' requests per join. |

## Gating and Guest Mode

- A learner who has not added the app sees "You are not allowed to use this
  Zoom App in guest mode" unless **Guest Mode** is on in the Production Surface
  page (turn on "Ability to test guest mode" while testing). On Windows, set
  `enableGuestModeTesting=true` under `[ZoomChat]` in
  `%APPDATA%\Zoom\data\Zoom.us.ini`. The host invites everyone with the SDK's
  `sendAppInvitationToAllParticipants`. Guests have no `uid`, cannot discover
  or start apps, call REST, or send invitations.
- Collaborate: stop the shared stage before Send to breakouts. Zoom will not
  let the panel end Collaborate from the sidecar copy; the panel says "Press
  Stop above".
- Zoom has **native breakout rooms** an app can create, assign, open, close,
  and broadcast to. Meet has none (`live-learning-sessions`).
- A room code comes from the meeting **UUID** (not the number), identical for
  every role; a breakout room has its own id. A browser tab keyed by the number
  landed in a different room.

## What the embedded browser refuses

`navigator.clipboard`, new windows, new-tab links, downloads, and any frame off
the allow list. Use the older copy command and a selectable text box, `openUrl`
to open a link in the person's own browser, Zoom's own Share for screens, and a
copy kept in the panel instead of a file download. Google's sign-in window
cannot open in the frame: the app opens your page in the person's own browser,
the person signs in there, and a short code shown on both screens pairs them (a
Worker KV hand-off: ten-minute pairing, one delivery, a hash of a secret, an
Origin-checked POST).

## Free Basic accounts

40-minute meetings, 100 participants, no co-host role (host-only controls are
the leader's), local recording only, no polls, REST recordings need Pro. A free
host that ends a meeting while a stage is shared can be locked out for eight
minutes: end with the toolbar End. A free account can own and develop an app.
Never use an account that belongs to someone else's organization, or change its
settings.

## Testing a real meeting

Host on the Mac, guest on a Windows PC, learner on an iPad
(`tools/zoom-test/zoom-meeting.sh`, `docs/DEVICE-HARNESSES.md`, "Video-call
apps"). No audio; under 35 minutes; end it honestly; quit Zoom on the guests;
window-only captures. Harness facts: Zoom's pop-up menus close when a separate
screenshot hides the other apps, so click and screenshot in one batch; the first
click after Zoom regains focus is swallowed, so click twice; the script prints
Accessibility points, not screenshot pixels; the app's name in Zoom's Apps list
follows the dashboard's name, so never depend on it. An Excalidraw board needs a
double-click to start text, and the harness cannot write the clipboard.
Two browser tabs prove nothing about what a second person sees.

## Submitting

Request to Share, then Production: `docs/store/ZOOM-MARKETPLACE.md`. Four rules
cannot wait for a document:

- **The Request to Share button submits at once, with no confirmation.** Never
  press a submit control to see what it asks. Ask the owner first.
- **Evidence is tool output:** CodeQL with each alert triaged and dismissed with
  a reason, ZAP passive baseline plus a triage note, the policies, an SSDLC.
  Describe only what exists.
- **Answers lead with what a person keeps of their own data,** worded from the
  live privacy page, never overclaiming.
- **An agent never enters bank, identity, or EU trader details.** The owner
  chooses the EU toggle, the email Zoom's document names, or entering them.

## Additive, always

A Zoom change in a shared file is gated (`in=zoom`) or purely additive, and the
whole site suite runs after any shared change. A Meet user must never see a
Zoom word, and the reverse.

## See also

- `google-meet-addon`: the sibling platform and the real-call testing rules.
- `live-learning-sessions`: the session model both platforms run.
- `store-submission-playbook`: the general listing and review craft.
- `review-demo-video`: if a review wants a video.
- `zero-cost-hosted-backend`: Workers Free numbers and the weekly-watch pattern.
- `installed-app-oauth`: sign-in from a surface that cannot open a window.
- `device-observation-harness`: the instrument rules.
