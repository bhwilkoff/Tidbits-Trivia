---
name: installed-app-oauth
description: "Use when an installed app (iOS, iPadOS, macOS, tvOS, Android, or a TV) signs a person in to a third-party provider such as Google, YouTube, or Twitch, or when a sign-in button, token refresh, or redirect breaks. An installed app is a public client and holds no secret. Carries picking the flow the provider really offers a public client (code plus PKCE, else the Device Code Grant, never implicit), the redirect scheme as the bundle identifier, clients bound to their platform, proving request shapes against the real endpoints before credentials exist, persisting every refreshed token, a missing credential as a state with a sentence, and the public client id that carries a shared quota. Triggers on OAuth, PKCE, Device Code, device flow, ASWebAuthenticationSession, redirect URI, custom scheme, refresh token, sign in with Google, YouTube sign-in, Twitch sign-in, invalid_client, client id, public client."
---

# OAuth from an installed app

Production lessons from Archive Watch, signing in to YouTube and Twitch
from iOS, macOS, tvOS, and Android (2026-09). An installed app is a
PUBLIC client: it can hold no client secret. For Sign in with Apple and
`ASWebAuthenticationSession` itself, read the `authentication` skill;
for where tokens and keys live, `secrets-without-bookkeeping`.

- **Use the flow each provider actually offers a public client.**
  Authorization code + PKCE (S256) where offered (Google). Where it is
  not (Twitch offers implicit or Device Code), use the **Device Code
  Grant**: implicit returns no refresh token, so the user re-authorizes
  every few hours. Device Code also runs unchanged on a TV (show the
  code + URL, poll the token endpoint). Read the provider's public-client
  docs first; "it's OAuth 2" is not an answer.
- **Redirect scheme = the bundle identifier**, not the reversed client
  id. The scheme must be in `Info.plist` at BUILD time and
  `ASWebAuthenticationSession` refuses to start without it; the reversed
  client id is unknown until someone pastes a client id into secrets.
- **Clients are bound to their platform.** Google refuses an iOS-type
  client from Android; Android needs its own client keyed on package +
  signing SHA-1 (one per signing key; see `per-ecosystem-sync-islands`).
- **Prove request SHAPES before credentials exist.** Send deliberately
  invalid client ids to the real endpoints: "invalid client" means the
  request was accepted; "missing required parameter" means it was not.
  Negative-control the check (the same request minus `grant_type` must
  read differently). Test PKCE against RFC 7636's published vector,
  never a golden file this code produced.
- **Always persist the refreshed token.** Some providers (Twitch) issue
  one-time-use refresh tokens; dropping the new one signs the user out
  on the next call. Tokens in the Keychain
  (`AfterFirstUnlockThisDeviceOnly`), Tink DataStore on Android.
- **A missing credential is a STATE with a sentence.** A build with no
  client id configured says sign-in is not set up in this build and
  disables the action; it never shows a button that fails. Same for a
  revoked or expired token (see `universal-feature-states`).
- **A surface that cannot open a sign-in window** (Meet's frames refuse
  `requestStorageAccess`; Zoom's embedded browser opens no windows) hands off
  through the person's own browser: the panel shows a short code, your page
  opens in the person's browser and signs in there, and a small Worker KV
  record (ten-minute pairing, one delivery, only a hash of a secret kept, an
  `Origin`-checked POST) passes the result back once. Never keep a refresh
  token on a server for this. Meet: `google-meet-addon`; Zoom: `zoom-apps`.
- **Ask for the narrowest scope and tell the reviewer why.** One file the person
  chooses means `drive.file` plus a one-time Picker, not a broad Sheets or Drive
  scope (`docs/store/GOOGLE-MEET-MARKETPLACE.md`).
- **The client id identifies the APP and is public by design**, but any
  per-app quota follows it and is spent for every user; see
  `third-party-revocation-resilience` "Shared per-app quotas".
