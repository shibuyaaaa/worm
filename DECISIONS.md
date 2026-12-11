# Decisions

Architecture, product-scope and cost decisions, newest first. One entry each:
date, decision, why.

## 2026-12-11 — Selfie read moves to shibuya-api (`POST /worm/selfie`)

- **What:** the onboarding selfie is read server-side. The app downscales it to
  1024px, posts it once, and gets back the same `SelfieAnalysis` (read,
  one-liner, observations, aesthetics, confidence). Same prompt as
  `SelfieVisionReader`. (Aaron, 2026-12-11)
- **Why:** TestFlight builds carry no Anthropic key, so the on-phone Claude call
  failed silently and the selfie never fed the dig's aesthetic seeds.
- **Privacy:** the photo now passes through shibuya-api on its way to the model
  (before, it went from the phone to Anthropic). It is never stored or logged;
  the route is stateless. App Store privacy answers should list photos as
  collected for app functionality, not linked to tracking.
- **Model and cost:** Gemini 3.8 Flash, low thinking, via the existing
  `GEMINI_API_KEY` (override with `WORM_SELFIE_MODEL`), matching the glance.
  One call per selfie: a fraction of a cent.
- **Fallback:** a local dev build with `WORM_ANTHROPIC_API_KEY` set still reads
  with Claude directly when the server doesn't answer.
- **Turned down:** an Anthropic key in the Release build (anyone with the build
  could pull it out).
- **Undo:** drop the route and `src/worm/selfie.ts`; the app falls back to the
  direct call in dev, and to no selfie read in Release.

## 2026-12-11 — "+" takes requests: playlists and "find me"

- **What:** whatever someone types into "+" goes to `POST /worm/ask`, which
  reads it as a playlist request, a "find me" request, or a note. Requests come
  back as real catalog tracks, added to the finds under "you asked for …";
  playlist requests also become a private playlist in their Spotify. Every ask
  goes into Worm's memory. (Aaron, 2026-12-11)
- **How tracks are chosen:** Gemini 3.8 Flash turns the ask + their taste into
  Spotify searches; the catalog decides what exists; known music is filtered
  out; the model picks by index only, so it can't invent songs. Not the full
  dig: requests are about what they asked for, not taste-derived trails, and
  this answers in ~20s instead of 1-2 minutes with no new table.
- **Playlists are made by the app**, with its own Spotify sign-in and a new
  `playlist-modify-private` scope (older sign-ins reconnect once), so the
  server never writes to anyone's Spotify or races the app's token.
- **Cost:** two Flash calls and ~8 catalog searches per ask.

## 2026-12-11 — Saved tracks, swipe to remove, and notes as Worm's memory

- **What:** the digging screen has a bottom bar: worm (log + finds), saved
  (hearted tracks) and + (tell Worm what to do better). Every track has a heart;
  swiping across a find removes it (swiping a saved track un-saves it). Notes,
  saves and removals are Worm's memory. (Aaron, 2026-12-11)
- **How memory reaches the dig:** kept on the phone (`WormMemory`) and sent with
  every profile upload as the "memory" text slice; the dig already reads text
  slices into its taste brief. No server change, no new table.
- **Finds never expire** still holds; a swipe is the only way one leaves.
- **Not yet:** memory isn't backed up server-side beyond the latest profile
  upload, and facets don't yet read it (they rewrite on artist changes only).

## 2026-12-11 — Facets of taste; digs and blurbs per facet

- **What:** shibuya-api writes a set of facets for each person: the distinct
  aesthetic identities in their taste, each written like a Curioso taste
  profile (name, core insight, dimensions, lineage, areas to explore). A facet
  is a sensibility, not a genre. Each dig is for one facet (the least recently
  dug), and each pick gets a blurb written for that facet, grounded in a web
  search about the song. Songs that don't fit the facet are framed as a way to
  expand the person's taste and who the song is really for. (Aaron, 2026-12-11)
- **Why:** pick explanations from the dig's notes read as jargon or fluff; a
  hand-written "Noir Mystic" profile produced blurbs that felt understood.
- **Models:** facets on Gemini 3.1 Pro (~30-45s, background, at most weekly per
  person); blurbs on Gemini 3.8 Flash with Google Search (~6s a song, in
  parallel). Pro and Flash with high thinking were tested for blurbs and were
  slower and less grounded.
- **Storage:** new `worm_facet` table (migration 157, append-only); blurbs and
  facet names live in the recommendation's editorial jsonb.
- **Cost:** facets a few cents per person per rewrite; blurbs are three grounded
  Flash calls per batch, so search-grounding fees apply per batch.
- **Undo:** drop the blurb and facet calls in `recommender.ts` and `routes.ts`;
  the app falls back to the older reasons. Drop `worm_facet`.
- **Also:** the finds header says "i've listened to N songs and found these",
  N being the real number of distinct songs the dig went through.

## 2026-12-11 — Finds never expire; one screen for digging and finds

- **What:** the waiting screen is one surface: the live digging log at the top,
  and everything Worm has found below it, oldest first, grouped by delivery
  date. A due batch is added to the bottom of that list; there is no separate
  "done digging" reveal screen or "see you tomorrow" step any more. (Aaron,
  2026-12-11)
- **Finds never expire** and are always on screen. This replaces the 2026-12-09
  rule that unsaved finds are gone the next day.
- **Storage:** a list on the phone (`DigCycleCoordinator.finds`,
  UserDefaults `worm.finds`), only ever appended to; a song already found is
  never added twice. Nothing clears it, including "Restart onboarding".
- **First finds right away:** with no finds yet, the app digs the most recent
  delivery slot that already passed (`dig/run` with `slot: "latest"`) and shows
  those picks the moment the dig returns, then digs the upcoming slot as usual.
  Using the past slot means the first delivery time still brings fresh picks.
  Cost: one extra dig per new user, once.
- **Not yet:** finds aren't backed up to shibuya-api, so a reinstall loses them,
  and batches delivered before this change aren't in the list.
- **Undo:** restore the `.arrived` transitions in `WormHomeView` (the reveal
  view is still there for the preview canvas).

## 2026-12-11 — Spotify first impression written by shibuya-api (`POST /worm/glance`)

- **What:** right after Spotify connects in onboarding, the app fetches four top
  lists (artists/tracks, short and long term, one page each, in parallel) and
  shibuya-api writes Worm's first impression from them: their musical aesthetic
  in a line, then what they'd walk out of. Prompt is the worm-prototype's
  `spotify_glance.txt`. The app shows it as Worm's messages: "ok, i've had a
  look", the aesthetic, then the walk-out (the counter-taste). (Aaron, 2026-12-11)
- **Why:** the old first insight waited on the heavy onboarding preview sync and
  then called Claude from the phone, which has no key, so it was slow and
  usually fell back to a template line.
- **Where:** production shibuya-api, not staging: the app already points at
  production `/worm`. Additive: one stateless route and `src/worm/glance.ts`.
- **Model and cost:** Gemini 3.8 Flash, low thinking, via shibuya-api's existing
  `GEMINI_API_KEY` (override with `WORM_GLANCE_MODEL`). On Aaron's real top
  lists, three runs each: Flash ~2s, the prototype's Gemini 3.1 Pro 10-13s, same
  quality and the same read. ~1.5k tokens in, ~100 out, once per onboarding:
  a fraction of a cent per user. (Aaron chose Flash, 2026-12-11)
- **Turned down:** Claude Sonnet (first draft; Aaron wanted the prototype's
  Gemini, which read well and ran fast); Gemini Pro (5x slower for no clear
  gain); an Anthropic key in the app build (ships the key); staging only
  (worm env not set up there).
- **Undo:** drop the route and `glance.ts`; the app falls back to the on-device
  first insight when the call fails.

## 2026-12-09 — Daily-five + public pick prototype (see `plan.md`)

- **Five finds per day, timed drop; unsaved finds are gone the next day.**
  Tests the daily ritual from the press release.
- **One optional post per day from today's finds; follow people and see their
  posts.** Tests whether people stake taste in public.
- **Posts stay on your profile; followers see only posts.** Saved finds and
  reactions are private. (Aaron, 2026-12-09)
- **Digs stay as they are; no cultural graph.** The existing dig already
  verifies every track against the Spotify catalog; a graph is a large build
  that doesn't answer the prototype's question.
- **Subscriptions (Worm Plus) and `/aux` move to v1.5.** Pricing in the FAQ is
  a placeholder until real cost per user is measured.
- **Prototype isolation:** branches only (`prototype/daily-five` in worm,
  `worm/daily-five-prototype` in shibuya-api), staging only, additive code in
  `src/worm/social/`, `worm_proto_*` tables with a drop script. Stays inside
  the shibuya-api monolith, touching as little existing code as possible.
- **Claude builds it.**
