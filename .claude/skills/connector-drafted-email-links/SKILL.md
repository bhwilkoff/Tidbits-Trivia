---
name: connector-drafted-email-links
description: "Use whenever an agent writes or edits a Gmail draft through the claude.ai Gmail connector (create_draft, update_draft) and the email holds any link or web address: a reviewer reply, an invitation, a support answer, a launch note. The connector rewrites every link into a google.com/url redirect, and the wrapped link is what gets sent. Carries the fix (write with the connector in htmlBody, restore the real targets in Gmail's own compose window, make Gmail save, prove it by reading the stored draft back), the lost first line of a plain-text body, the send-as address a draft takes by default, and email formatting in real HTML rather than Markdown marks. Triggers on Gmail draft, draft a reply, email with a link, google.com/url, wrapped links, redirect links in email, create_draft, update_draft."
---

# Links that survive a connector-drafted email

## The rule

A draft written through the claude.ai Gmail connector is not ready to
send until a read-back of the stored draft shows every link going
straight to its real address. Never report the links as clean without
that read-back.

## Why

The connector (`create_draft`, `update_draft`) rewrites every link in the
body into `https://www.google.com/url?q=<real>&source=gmail&ust=...&sa=E`.
It does this to plain-text URLs, to bare domains with no `https://`, and
to explicit `<a href>` in `htmlBody`, and the wrapped address is what is
stored and sent. No setting changes it (public reports from June 2026
on). Links typed or edited in Gmail's own compose window stay direct.
Measured with read-backs on 2026-11-23, while replying to a Google
verification reviewer.

Two more things the same read-backs found:

- **A plain-text `body` once lost its first line.** Use `htmlBody`.
- **A draft takes the account's default send-as address**, which may be
  an alias rather than the address the email came to, even before anyone
  opens it in a browser.

## Steps

1. **Write the draft with the connector**, in `htmlBody`, every link as
   an explicit `<a href="https://real.address/">readable text</a>`. For a
   reply, pass `replyToMessageId` and the `Re:` subject. Use the
   connector for the account the email came to (each account has its own
   tool; its description names the address).
2. **Open the draft in Gmail** in the browser profile signed in to that
   account, from the `viewUrl` the connector returned. It may open
   minimized as a bar at the bottom right, with a body that measures 0 by
   0; click the bar to expand it.
3. **Restore the real links** by running `fix_links.js` (in this folder)
   in that tab, with `MARKER` set to a distinctive phrase from the draft's
   first line so it edits the right compose box. It prints each link it
   fixed and the addresses left.
4. **Make Gmail save.** Gmail saves on edits, not on DOM changes: click
   inside your own text (not on a link), press End, space, Backspace, and
   wait about five seconds.
5. **Read it back** with `get_draft` and `messageFormat: FULL_CONTENT`.
   Every link in your part of the body must be the real address. Links in
   the quoted original are the sender's and may stay as they are; say so.
   Check `sender` too; if it is the wrong address, pick the right one in
   the compose window's From menu, repeat step 4, and read back again.
6. **Close the tab you opened.** Leave the draft for the owner to send
   unless they asked you, in their own words, to send it.

If the read-back still shows wrapped links, the save did not happen:
repeat step 4 once and read back again. Keep the draft's ID, and make
every wording change before steps 2 to 5: an `update_draft` after the fix
wraps the links again.

## Formatting

Format the email the way a person does in Gmail, never as plain text with
Markdown marks. The connector keeps these tags (checked by read-back on
the same day):

- Paragraphs as `<p>`, one idea each; `<br>` only inside an address or a
  signature.
- Steps as `<ol><li>`, other items as `<ul><li>`. Never a typed "1." or a
  line starting with "-".
- `<b>` for the one or two words a reader must not miss, `<i>` for
  titles. Never `**` or `_`.
- A short label as a bold paragraph, not `<h1>` to `<h3>`, which render
  oversized.
- A sentence quoted from someone else's email in `<blockquote>`.
- Readable link text where it reads naturally; the bare address only when
  the reader needs to see or copy it.
- No tables, colors, fonts, or inline styles.

## Limits

- Only the owner's own drafts, in their own signed-in browser profile.
  Never type a password; if Gmail asks to sign in, ask the owner.
- Sending stays with the owner.
