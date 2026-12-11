# Worm — plan: feedback round 1 (chat, recs as messages, onboarding feeding)

> Status: **plan, not started** (2026-12-11). From tester feedback, verbatim
> below. Steps run in order; each ships on its own. `docs/vision.md` stays the
> source of truth for tone. Runs alongside `2026-12-11-ask-and-memory.md`
> (steps 4-6 there are unchanged; the chat here is where "what Worm took" will
> show).

## The feedback

**Onboarding**
- Let people choose how many songs it gives them.
- Worm is too big; they want to feed it for a while.
- Whenever a user says something, feed the worm the logo of that thing or a
  representative emoji (Spotify data → the Spotify logo).

**UI**
- Make it feel like a chat app. The user can Shazam or take photos to talk to
  Worm as well as type; next to that, a heart that just opens favourited tracks.
- Recs should feel like a message, not a magazine: each rec in a chat bubble.
- More metadata: how popular the artist is, are they trending, followers /
  listeners. The blurb becomes a short headline.
- Thinking state smaller: one thing at a time, three dots in front, above the chat.

## What this means for the app

The digging screen becomes **one chat thread with Worm**:

- Worm's messages: each day's finds (one bubble per song), replies to asks,
  and the one-line "what i took" from the memory plan.
- Their messages: whatever they typed, shazamed or photographed.
- At the top, above the thread: Worm's current thought, one line, `• • •` in
  front ("going through 1970s lagos funk"), replacing the tall digging log.
- At the bottom, a composer: text field, camera, Shazam, and a heart that
  opens saved tracks. It replaces the bottom bar (worm / saved / +) and the
  "+" sheet.

## The steps, in order

### 1. Recs as messages: bubbles, headline, numbers

- **Bubble:** a song as a compact chat bubble from Worm: cover, title,
  artist, a one-line headline, play preview, heart, open in Spotify. Swipe to
  remove stays. Asked-for artists and albums (the subject cards) become
  bubbles too.
- **Headline:** the blurb writer (`blurbs.ts`) also writes a headline: under
  ~8 words, plain, the reason in one breath ("the hopeful side of your 3am
  ghost"). The bubble shows the headline; tapping opens the longer blurb.
  Old finds without one show the first sentence of the blurb.
- **Numbers:** for each pick's lead artist, Spotify followers and popularity
  (0-100), looked up when the pick is hydrated and stored in the
  recommendation's editorial. Shown small: "12k followers · deep cut" (low
  popularity) or "· well known".
- **Trending (later):** Spotify has no trending or monthly listeners. Record
  popularity and followers each time an artist is looked up (a small
  `worm_artist_stat` table) and call an artist trending when followers grow
  fast week on week. Needs a few weeks of data before it means anything, so it
  starts recording now and shows later.
- **Server:** `blurbs.ts` headline; artist lookup in hydration; new editorial
  fields. **App:** `FindBubble`, replacing `FindRow` in the thread.

### 2. The thread and the composer

- **Thread:** finds batches, asks and replies in one scrolling conversation,
  oldest at the top, newest at the bottom, like Messages. Daily finds arrive as
  a short Worm line ("found you three") then the bubbles. Their "+" asks show
  as their own messages, with Worm's reply and results under them.
- **Composer:** text field (sends to `/worm/ask`, as "+" does now), camera,
  Shazam, heart (opens Saved, nothing else).
- **Photos:** a photo goes to the server with the ask ("what goes with this",
  or no text at all), read like the selfie, and answered as a find. Needs
  `/worm/ask` to accept an image.
- **Shazam:** ShazamKit hears the song playing, the match shows as their
  message ("this one"), and Worm answers with a find built from it ("more like
  this", the artist, or the album). Needs the ShazamKit capability turned on for
  `com.shibuya.worm` in the Apple developer account, and a microphone usage
  string.
- **Memory list:** "what i remember" moves out of the "+" sheet into a screen
  off the heart or the header.

### 3. A smaller thinking state

- One line above the thread: three animated dots, then the step Worm is on,
  changing one at a time, from the same feed the digging log reads.
- The full log stays one tap away for anyone who wants it.

### 4. Onboarding: feeding the worm

- **Smaller worm, more meals:** the worm starts smaller and grows a little
  with each thing it's fed, so it's still small after onboarding and keeps
  growing with use.
- **Feed it what they give it:** each input is fed as a morsel with its mark:
  the Spotify logo for Spotify, a camera for the selfie, and for things they
  say, an emoji the server picks for the message (🎷 for "teach me jazz").
  `/worm/ask` returns that emoji, so the chat feeds the worm too.
- **How many songs:** a step in onboarding ("how many a day?"), 1 to 5,
  default 3, changeable later. Saved with the profile; the dig asks the ranker
  for that many and the delivery holds that many slots. This is the biggest
  server change in the round: `rank.ts`, the judge's three-slot rule in
  `recommender.ts`, and the cost per dig grows with the count.

## Order, and why

The chat is the core of the feedback and recs-as-messages is most of what
makes it feel like one, so it comes first, then the thread and composer that
hold the bubbles, then the smaller thinking state that sits above them.
Onboarding goes last because another agent is working on onboarding now, and
the song count is the riskiest server change.

## Open questions

- **Song count range:** 1-5? More songs per dig costs more and needs a bigger
  pool to stay good.
- **Photos as asks:** only "find me music for this", or should a photo also be
  remembered about them (a place, a mood) like the selfie?
- **Saved:** does the heart open a list of saved tracks only, or also asked-for
  artists and albums they saved?
