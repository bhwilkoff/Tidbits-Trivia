---
name: short-video-editing
description: Use when cutting a short vertical video (a Reel, Short, TikTok or story) by hand from real footage with ffmpeg and Pillow, such as a montage of old footage under building text, a supercut of film clips, a narrated recut of an archive film, or a photo and Live Photo reel. Carries the script-per-batch pipeline, frame geometry and safe bands, clean cuts in pauses, whole-frame and PCM joins, shot-boundary hygiene, dissolves that keep caption timing, the silent-montage and kept-dialogue sound modes, caption verification by re-hearing, storytelling rules the owner enforced (one premise, fixed roles, play the whole sentence), sourcing from Photos and archive.org, and the check sheet. Triggers on Reel, montage, supercut, recut, video yearbook, Live Photo video, ffmpeg concat, cut on a pause, word clipped at a join, A/V drift, dissolve, cropdetect, burned caption, whisper, end card, check sheet, "the cut feels abrupt".
---

# Short Video Editing

Learned on a volunteer campaign that built its Reels from the
organizer's phone, alumni-uploaded video yearbooks, public-domain
films on archive.org and a classroom film, each one a small Python
script. Every rule below is a correction the owner made after seeing a
cut. `tools/reel_kit.py` carries the reusable parts.

For an UNATTENDED daily posting program (safe areas, per-platform
caption order, cadence, metrics), see `social-video-teaser-craft`. For
what a post should say, see `social-post-craft`. Before anything with
people in it is published, run `media-privacy-review`.

## 1. One script per batch, data at the top

- Every Reel is a script whose top is a table of beats: `(source, in,
  out, lines on screen, spoken caption, options)`, then an end card.
  Edits are table edits, not timeline drags, and a diff shows exactly
  what changed between two cuts.
- Rebuilding has to be one command. On election night a new vote count
  landed every few hours, and one command re-rendered every image and
  the Reel. A hand edit would have been stale by the next upload.
- A live number in a picture is floored ("more than 23,000") or marked
  as moving ("22,770 and counting"), so the picture stays true while the
  count moves. Say
  the final word ("passed") only when the people who decide that have
  called it, and change one caption line, not the whole set.
- Read a results feed for what it measures. A county-wide count of
  ballots still uncounted is not your measure's count when most of the
  county cannot vote on it (an agent made that mistake until a volunteer
  caught it), and a feed's "final upload" flag can be on for places
  still counting.
- Every render writes a check sheet beside the video (section 10). A run
  without one is not finished.

## 2. Two ways to render

**Frame pipe** (montages, photo reels): decode each source to RGB
frames, draw text on every frame with Pillow, and write raw frames to
one `ffmpeg -f rawvideo -pix_fmt rgb24 -s 1080x1920 -r 30 -i -` encoder.
Total control over text per frame, a push-in on stills, and no audio
graph to get wrong. Use it whenever the video is silent.

**Segments + concat** (anything with kept sound): render each beat as
its own file (video with a PNG overlay, audio as PCM), join with the
concat demuxer and `-c copy`, then encode the audio ONCE at the end
(`loudnorm=I=-16:TP=-1.5:LRA=11`, AAC 192k, `+faststart`). Encoding
AAC per segment and then joining puts a priming gap and drift at every
seam.

## 3. Frame geometry

- 1080x1920. The top 250 px and bottom 480 px belong to the app's
  chrome. Every text block asserts it ends inside its band, and the
  script stops with an error if a line is too wide or overruns. Do not
  eyeball it: the fix is a number.
- Old 4:3 footage goes in its own box (960x720 or 1000x750) at its own
  aspect, with title text above and spoken captions below. Nothing
  overlaps the picture.
- Find the real picture before you scale it. Run `cropdetect` over the
  beat and take the most common answer (`reel_kit.crop_of`). Letterbox
  bars scaled into the box shrink the picture for nothing.
- Crop out what is burned into a source: another language's subtitles
  (crop the bottom fifth), a news ticker, an "internal use only" stamp,
  a VHS capture's ragged edge (trim a few pixels on every side before
  scaling).
- A recut of a video that already has its own title burned above the
  film: crop to the film band and lay your own words where theirs were.
- A wide group photo going to 9:16: slide the crop window across the
  photo over the shot so nobody is cut in half, or show the whole photo
  over a blurred copy of itself. A wide shot that cannot go 4:5 without
  losing people goes square.
- A Facebook cover is shown cropped to a narrower center on phones.
  Keep every word and logo inside the middle 1080 px of a 1640x624
  cover.

## 4. Text that looks native

- The owner asked that nothing look AI-made. Real footage, no filters,
  and on-screen text in the platform's own plain style: black type on
  its own white rounded highlight, one highlight per line
  (`reel_kit.classic`). A designed lower third reads as an ad.
- Lines BUILD across a montage: "This community helped pay for" stays
  up while "their teachers," then "their classrooms," then "and their
  Friday nights." are added beat by beat. The viewer reads one new line
  per shot.
- A line says something the picture does not. "The science labs, the
  choir risers..." just lists what is on screen. Tie the shot to who
  paid for it or taught it.
- When text sits over speech, the headline paraphrases the line under
  it. A headline about one idea over narration about another splits the
  viewer's attention and neither lands.
- Larger type than feels necessary. These are read on a phone, muted,
  in a second.
- Headlines that might not fit: shrink the font in steps until it fits
  the width, rather than wrapping a headline.
- For real typography (the brand's web fonts), render each text state
  as a transparent PNG in headless Chrome with the fonts installed
  locally, assert every block inside its band there, and overlay the
  PNGs. Pillow is enough for the platform's plain style.
- Export 9:16 for Reels and Stories and 4:5 for the feed, laid out for
  each, with the post copy and alt text written beside them.

## 5. Cuts

**Never clip a word.** A clip tool that exports each clip cut tight to
its subtitle cue loses first and last words regularly, and a clipped
word at a join reads as a glitch. The owner: "I want the transitions to
be seamless and not distracting."

- Pull every source again from the original with about 3 seconds of
  padding on each side (`reel_kit.fetch_padded`). If the clip tool keeps a
  project file with each clip's source URL and range, read that rather
  than the exported clips.
- Put every in and out point inside a pause measured on the loudness
  envelope (`reel_kit.pauses`). Whisper's word timestamps run up to a
  second early, so never cut on them.
- Fade the audio 60 ms in and 100 ms out, inside the pause. When a
  speaker leaves only a 60 ms gap before the next line, shorten the
  fade to 50 ms rather than moving the cut into a word.
- Let a laugh after a line ring and fade it over about half a second.
  Chopping it reads as a mistake.
- A shot with no dialogue can carry a line from another film, mixed
  over it with `amix=normalize=0`. A silent room of raised hands with
  another film's chairman saying "The ayes have it." over it was the
  strongest beat in its Reel.
- Cut each segment to a whole number of frames, and pad or trim its
  audio to exactly that length (`apad,atrim=0:<d>`). A segment whose
  audio is a few milliseconds longer than its video drifts the sync
  further at every join.
- Keep audio as 48 kHz stereo PCM until the final encode.

**Shot boundaries.** Footage that was already edited (a video yearbook,
a film) has its own cuts and dissolves inside your window.

- Start each cut two frames after a detected scene change, so no shot
  opens on the tail of the source's own dissolve.
- Find shot bounds by frame-difference spikes (`reel_kit.py shot
  src@seconds`), or ffmpeg's `select='gt(scene,0.25)'`.
- Check the first, middle and LAST frame of every cut. A hidden scene
  change shows up as a different picture at one end. One cut carried a
  0.23 s flash of a teacher's face at the start of the closing shot,
  and the owner called it out: it "gets in the way and distracts from
  the final message."
- No shot under about 1.5 to 2 seconds in a narrated cut. Fast montages
  can go to about a second.
- When cuts still feel abrupt, put a 0.5 s dissolve on every join,
  CENTERED on the edge, so the caption timing does not move. Where a
  stray shot sits beside an edge, borrow the dissolve's frames only
  from the safe side. Crossfade music clips (`acrossfade` with a qsin
  curve, about 0.6 s).
- About a second of breath between beats (0.76 to 1.04 s measured on
  the cut the owner accepted). Narration that runs straight into the
  next beat sounds rushed.

## 6. Sound: two modes

- **Silent montage.** Montages of old footage and photo reels render
  with NO audio track, and the person posting picks a sound in the
  Instagram or Facebook Reels editor. Original yearbook music is almost
  never usable, and the platform's own sounds help reach. Never a
  single scene with its source audio: two yearbook Reels built that way
  were rejected ("Please rise" repeated itself and built to nothing).
- **Kept dialogue.** When the words ARE the point (a film supercut, a
  narrated recut), keep the source audio, normalize once at the end,
  and burn the spoken line as a caption that is verified (section 7).
- After rendering a kept-audio cut, measure it (`reel_kit.has_audio`,
  mean volume above -60 dB). A render that lost its audio looks fine in
  every frame.
- This is the opposite of the teaser skill's "every teaser carries
  sound", and both are right: an unattended poster has nobody to add a
  sound, while a person posting a montage adds one in the app.

## 7. A burned caption must be heard

- Transcribe each beat's window (whisper.cpp `small.en` is enough) and
  score the share of the caption's CONTENT words that were heard, with
  stopwords dropped and a small homophone map ("eyes" for "ayes").
  Refuse the render under 0.6, and treat "could not check" (no model,
  no words) as a refusal, never a pass (`reel_kit.heard`).
- After the final render, transcribe the whole thing again and compare
  it to the captions. That second pass is what lets you say the words
  match.
- Whisper hallucinates over music ("www.mooji.org" appeared in a
  music-only clip). Run a voice-activity pass before believing speech
  in a music bed. A hallucination fails to match, so it fails safe for
  verification, which is why the same tool is fine for checking and
  wrong for writing captions.

## 8. Storytelling the owner enforced

Each of these was a rejected cut.

- **One premise, and every shot pays it off.** A Halloween get-out-the-
  vote Reel mixed the dogs from last week, skeletons and a day count,
  and came back: "needs to actually make sense." The rebuild was one
  ranked list ("the scariest things around here this October"), ending
  on a ballot still on the counter at 7:01 p.m. on Election Day. Cut the
  cute shot that does not fit the bit.
- **Do not reuse a subject.** The same followers saw last week's Reel.
  Before building, look at what already went out.
- **Fixed roles.** In a recut of a classroom film, who was learning and
  who was teaching drifted from beat to beat. The rebuild fixed them:
  the child is always the learner, the teacher always the teacher, and
  "we" arrive only for the ask.
- **Play the whole sentence.** A beat that opened mid-sentence ("to
  know each child better...") "doesn't make sense as the next line."
  It now plays from the start of the sentence, which also named the
  teacher once.
- **Use the source for what is universal, not to retell it.** "We are
  not trying to retell the story from the original movie. We are also
  not trying to liken things to the 1950s." Cut the plot, the character
  names and the period framing, and keep the lines that are true of any
  school in any decade.
- **Build every scene toward the same idea.** Scenes that are merely
  similar, "smashed together", do not add up.
- **End on the yes.** The supercut's last shot was a room raising hands
  for yes, chosen over a shot that also called for the nays: "the focus
  is on voting Yes."
- **End on the ask.** An end card with the headline, the mark, the
  measure named in full, and the deadline. On organic posts, no paid-for
  line (see `social-post-craft`).
- **Report a length change when you deliver.** The owner noticed shots
  and length had changed between versions before being told. A
  storytelling pass that adds pauses can move a cut from 60 to 67 s.
  Say so, and prove what did not change with `framemd5`.

## 9. Sourcing

- **Live Photos are free video**: about 1.5 to 3 s of 1440x1920 motion
  per photo. Crop to 9:16. If one runs short of its slot, ping-pong it
  (forward, then reversed) rather than freezing.
- **Stills** get a slow push-in (about 6% over the shot) so a photo
  reel does not read as a slideshow.
- **macOS Photos**: copy `Photos.sqlite` and its `-wal` to a scratch
  folder and query `ZASSET` (`ZUUID`, `ZDIRECTORY`, `ZDATECREATED +
  978307200` for Unix time, `ZKIND` 1 for video, `ZKINDSUBTYPE` 2 for
  Live). Make contact sheets from
  `resources/derivatives/<ZDIRECTORY>/<uuid>_1_105_c.jpeg`. Originals
  and Live clips are often only in iCloud, so ask Photos to export them
  (`tools/photos_export.applescript`, which gives HEIC and MOV pairs).
  GPS guesses are unreliable: look at the sheet.
- **Giving an agent the Photos library**: the allow rules (Read on
  `~/Pictures`, `cp` from it, `sqlite3`, `sips`, `ffmpeg`, `ffprobe`) go
  in the owner's USER settings (`~/.claude/settings.json`), added by the
  owner through `/permissions` one rule at a time. A project-level auto
  mode allowance is ignored, and the agent cannot edit that file itself.
  Copy picks into a gitignored folder, never anywhere committed.
- **Write down where each source came from the day you get it**: the
  upload, the uploader, the permission. One volunteer-shared file behind
  the best-performing Reel could not be traced back after the campaign.
- **Survey long footage before choosing**: timestamped contact sheets,
  one thumbnail every few seconds, labeled with each frame's TRUE
  presentation time (`reel_kit.py survey`). A label computed from the
  thumbnail's index drifts on variable-frame-rate captures. Then
  transcribe the whole source once and read the transcript beside the
  sheets.
- **Scanned yearbooks** on archive.org: `pdftoppm -r 18` for contact
  sheets of every page, then the chosen pages at native resolution.
  Same-named items are often other schools in other states, so keep
  exact item links.
- **archive.org films**: check the item name and uploader for signs of
  a rip of a film still under copyright ("blu-ray", a release group's
  tag) and drop it. An uploader's license claim is not evidence (one
  "I Love Lucy" upload was tagged Creative Commons). See
  `internet-archive-source` and `evidence-gated-catalog-curation`.
- Permission to post is not permission to republish. Keep a sources
  page that links each source with its rights note, rather than copying
  the files into a public repository.

## 10. A showcase reel from a recorded call (16:9)

Learned cutting a sizzle reel from a two-hour Zoom showcase of apps built by
educators, for a university-wide showing (December 2026). Each rule is a
correction the owner made after seeing a cut.

- **One section per presenter, in the order they presented**, opened by a
  short title card naming them and their work. Not a string of quotes, and
  never a name plate laid over their slides.
- **Choose the sound and the picture separately.** The sound is the
  presenter's single best plain description of the app: what it is, what it
  does, who it is for (whole sentences, cut in pauses). The picture is the
  clearest footage of that app WORKING (something changing on screen), taken
  from anywhere in their demo, in two or three held shots. Talking heads,
  title slides and "read more at" lines are the weakest choices; detail-level
  numbers ("in the weeds") are wrong for an overview audience.
- **Never a montage under a voice.** Shots under about four seconds, or a
  picture unrelated to the words, read as rapid fire and disconnected.
- **Show the whole browser window**, tabs and address bar included, fitted
  inside the frame over a blurred, darkened copy of itself. Crop away only
  the desktop, the dock and the call's own video tiles. Cropping into an app
  to fill 16:9 hides what is happening.
- **Blur by purpose.** For an internal audience, never blur content. Blur or
  crop a face only when it is out of sync with the audio (a presenter's
  webcam tile over footage from another moment); cover a tile with the
  panel's own color rather than leave a talking head that does not match.
- **Moving slides must be shown moving.** A presentation sits still between
  clicks, so find the animation bursts by frame difference (pixels that
  change per half second) and place every shot inside one, ending before the
  next slide appears (a read-ahead of a few frames can leak it).
- **One section per person, the owner's included.** Two clips about one
  person's work are one section whose lines hand off to each other, not two
  sections "slammed together".
- **Use the brand the audience lives in** (the institution's brand standards
  and its own logo file), not platform-native social styling.
- **Spell names the way they resolve** (a site at ideasatplay.org is never
  "Ideas@Play").
- **Run heavy jobs at low priority with few threads** (`nice -n 20`, `-t 4`):
  a full-speed whisper run on a long recording takes the owner's computer.
- **Capture only a window, never the screen**, when the source is a live app
  on the owner's computer (`screencapture -l <window number>`): a region
  capture once caught a private chat that happened to be in front.

## 11. Check before you hand it off

- The check sheet: one frame from the middle of every beat plus the end
  card, tiled, written beside the video. Read it.
- Look at every text state, not just one frame per beat. A recut had 21
  text states, and each one was sampled.
- Look for people and personal information in frames, especially in
  sources that were blurred in an earlier post (`media-privacy-review`).
  A raw postcard photo put a voter's name and address into a draft Reel
  and was caught only on a frame check.
- Say what was NOT checked when you hand it off: "not watched on a
  phone", "audio not listened to". Frames, transcripts and loudness
  traces are evidence. They are not watching it.

## See also

- [[social-video-teaser-craft]], unattended video posting
- [[social-post-craft]], what the post says and where it goes
- [[media-privacy-review]], before people's pictures go public
- [[internet-archive-source]], reading archive.org honestly
