---
name: media-privacy-review
description: Use before publishing any photo or video with people, homes, handwriting or documents in it, whether that's a social post, a Reel, a public media archive, a repository made public, or a template that carries an earlier project's media. Carries deciding the rule first (children judged by their age today), what to look for (faces, handwriting, addresses, plates, marked ballots, hidden GPS), a Vision face-and-text scan as a pointer and never a verdict, contact sheets and a person's final call, blurred versions over raw originals, an allowlist build, metadata stripped and verified by parsing, a rescan of the finished set, a scanner that can lie, and why permission to post is not permission to republish. Triggers on publish photos, public archive, media archive, faces, kids in photos, blur, redact, EXIF, GPS metadata, Live Photo, PII, personal information, release form, "make the repo public", orphan branch, allowlist.
---

# Media Privacy Review

Learned closing out a volunteer campaign whose photos and video went
into a public archive branch after the election. Publishing cannot
really be undone (a pushed file is cloned, cached and indexed), so this
runs BEFORE anything is pushed or posted, and a person makes the final
call on every file.

## 1. Decide the rule first

Write the rule down before looking at a single file. That campaign's
rule, from the repository owner: "The only thing that I don't want to
put into the full repository is personally identifiable information or
the faces of any children in our images. All of the adults are fine to
include."

- **"Children" means people who are children TODAY.** A student in a
  1993 yearbook is an adult now, and may be a grandparent. An agent kept
  1990s throwback Reels out of the archive as "children's faces", and the
  owner corrected it: "Those people aren't students. They are parents and
  grandparents now." Rights and personal information still apply to
  them.
- **Personal information stays personal even when it was already
  posted.** A home, a license plate or a voter's name is out, even if a
  campaign post showed it once.
- **When unsure, leave it out.**
- Decide early how a project will handle kids in pictures. Covering
  faces with emoji in posts worked but was clumsy, and every shot edited
  that way is a shot to skip later.

## 2. What to look for

- **Kids**, including in the background and in reflections.
- **Handwriting.** Signed yearbook pages can hold names and phone
  numbers that text recognition misses. Drop any page that has or may
  have handwriting.
- **Home addresses**: envelopes, postcards, house numbers, a planter
  with a number on it, a yard sign in front of a recognizable house.
- **Names**: letters, name tags, envelopes.
- **License plates.**
- **Marked ballots.** A person's own is their choice. Never publish
  someone else's. Envelope selfies, never the ballot.
- **Hidden data.** Phone photos and Live Photos store GPS location and
  the device. A yard-sign photo can give away a home's exact location
  without showing a house number.
- **Things that are not what the thumbnail suggests.** Look at full size
  before deciding what a picture shows.

## 3. The process

1. **List every file**, and set aside whole groups that cannot be
   published (third-party news footage, anything you only had permission
   to post).
2. **Scan** with `tools/media_scan.swift` (Apple Vision: face rectangles
   and recognized text for every image), and for video, on frames
   sampled every second or two (`ffmpeg -i clip.mov -vf fps=1/2
   frames/%04d.jpg`). The scan says where to LOOK. It misses
   faces, and it cannot tell a child from an adult.
3. **Look at every remaining file** on contact sheets, and at full size
   where the scan or the sheet raises anything. A person decides.
4. **Use the blurred version** of a picture wherever one exists. The raw
   original of a blurred picture is not safe just because the post was.
   Late in that campaign a new Reel build picked up raw postcard photos
   instead of the blurred ones and put a voter's name and address in a
   draft, which was caught only by looking at a single frame. Every
   later reuse pulls from the blurred set, never the photo library.
5. **Blur with soft edges** (a Gaussian blur through a rounded,
   feathered mask) so it reads as focus rather than a sticker, and blur
   generously: handwriting is legible at surprisingly low resolution.
6. **Build from an allowlist.** A file is published only if it is named.
   A denylist misses whatever nobody thought of.
7. **Rebuild every file without metadata**, then confirm it by READING
   THE FILE STRUCTURE (exiftool, or parsing the container). A plain text
   search for "GPS" gives false alarms in compressed data and misses
   tags stored in binary.
8. **Scan the finished set again**, and search every text file in it for
   emails, phone numbers and street addresses.

## 4. The scanner can lie

The first scan reported no faces in any still photo. That was a bug in
the script, and it was noticed only because the party photos were obviously full of faces. A clean result from a
broken tool looks exactly like a clean result. Before trusting a scan,
run it on a file you KNOW has a face and a line of text, and treat zero
findings across a whole set as a reason to check the tool.

## 5. Rights are a separate question

- Permission to post is not permission to republish. A TV station let
  the campaign use and edit its segment, and the district let it edit a
  podcast. Neither is permission to put the files in a public archive,
  so they stayed out.
- Alumni uploads of school videos are not clearly the rights holders'.
  Ask the uploader, credit them, and tell the school.
- Keep a sources page that links each outside source with its rights
  note, rather than copying the files.
- Keep big media out of the main branch. An orphan branch (built from
  the allowlist) kept a 300 MB archive out of every template clone and
  off the static site host, and files over 100 MB cannot go to GitHub
  at all, so link those.

## 6. What a machine got wrong

An AI assistant did most of the building on that campaign and was a
real help. It also made these mistakes, every one caught by a person
looking:

- built a concept around a school concert because a video was
  timestamped on election night;
- called trays of 3D-printed sheep campaign buttons from a thumbnail;
- put raw photos with a voter's name and address into a draft;
- kept adults' throwback footage out of the archive as "children".

So a person looks at everything before it goes out.

## 7. Review artifacts: store screenshots, review videos, scan reports

- **Capture one window, never a display.** A display capture once caught an
  applicant's data and a desktop capture caught a mail window.
- **Read every frame, and run OCR over it** (`tesseract`) for words that must
  not appear (the other platform's name, test text, a name that is not the
  demo's). Zoom's own labels (the word "Meeting") are the only near matches.
- **Choose warm, uncontroversial content** for public screenshots; a medical or
  political example invites a conversation the screenshot was never meant to
  start.
- **Keep scan reports and evidence out of a public repository,** and never put
  an owner's street address, phone, or personal email in one. Dashboard fields
  that need them are typed in the dashboard.
- **A subagent that is debugging must not read the owner's browser tabs.** Tab
  titles and URLs are private.

## See also

- [[short-video-editing]], frame checks on every render
- [[social-post-craft]], what goes in a post
- [[secrets-without-bookkeeping]], the same allowlist-and-scan posture
  for keys
