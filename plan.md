# Worm — plan: from daily pick to daily ritual + public pick

> Status: **plan, not started.** Inputs: press release, consumer FAQ, business
> FAQ, plus Aaron's answers (2026-12-09). `docs/vision.md` stays the source of
> truth for tone and the anti-slop bar. Decisions land in `DECISIONS.md`.
> Items marked **[assumed]** are Claude's defaults — overrule any of them.

## 1. Goal

Build a **prototype** that answers one question: *will people come back daily
for five finds, and stake one in public?* That's the core of the press release
("one daily slot to stake your taste on") minus everything that doesn't test it.

It is a prototype: it lives on branches, runs against staging, and can be
deleted in an afternoon without touching anything that ships today.

## 2. Where we are today

- iOS app (SwiftUI, iOS 17+) with six integrated nodes — Spotify, Apple Music,
  YouTube, Contacts, Photos, Calendar — plus a selfie. Each reduces on-device to
  compact facts; all of them are uploaded to the dig as `WormNodes`.
- Backend: `shibuya-api/src/worm` — dig (seeds → hero journeys → trails →
  scout/assay/foreman over Spotify search → popularity ceiling + novelty filter
  → judge → exact Spotify catalog verification), daily scheduler, push.
- Home: setup, naming, delivery time, digging log, **one** daily reveal.
- Identity is a device install id. No accounts, no social, no payments.
- Only Spotify syncs headless; other nodes refresh when the app uploads.

## 3. What the prototype adds

| Feature | Behaviour |
|---|---|
| **Five finds, timed drop** | At the user's delivery time, 5 finds land (today: 1). Each keeps its trail story. React (hit / miss + optional why) and save. Next drop replaces them — unsaved finds are gone. |
| **One post a day** | Pick one of today's finds to post with a short take. Exactly one per day, enforced server-side. Optional — private digging is the default. |
| **Follow + feed** | Follow people; the feed shows today's posts from people you follow, newest first. Their profile shows their post history. |
| **Most-saved today** | One community slot: the most-saved posted track of the day, so a new user's feed isn't empty. |
| **Accounts (lazy)** | Onboarding stays account-free. Sign in with Apple + handle only when you first post or follow. Device id is linked to the account. **[assumed]** |
| **Safety floor** | Report a post, block a user, admin hide. Required by App Store review for user-generated content. **[assumed]** |

"See what they listen to" = their posts only. Saved finds and reactions stay
private. Posts stay on your profile permanently (only unsaved finds expire).

## 4. Out of scope

- **Cultural graph / enrichment service** — digs stay as they are.
- **v1.5:** Worm Plus subscription (StoreKit) and `/aux` situational playlists.
- **Later / unassigned [assumed]:** chat thread with the worm, ShazamKit
  "song in a bar", new-release alerts, screenshot-to-anchors onboarding,
  Taste Portrait, worm birthday/evolving look, TIDAL/Deezer, public web pages
  for shared picks, curator discovery by taste overlap.
- Everything the business FAQ already lists (Android, in-app playback, SMS,
  label promotion, insights product, newsletter, DJ export).

## 5. Prototype isolation (easy to delete)

- **worm repo:** branch `prototype/daily-five`. All new UI behind a
  `DevFlags.socialPrototype` flag; new files in `Worm/Social/`. Deleting =
  delete the branch.
- **shibuya-api:** branch `worm/daily-five-prototype`, deployed to **staging
  only**. Additive only:
  - new code in `src/worm/social/` with its own router, mounted with one line
    inside the existing `src/worm/routes.ts` (no change to `src/index.ts`);
  - new tables prefixed `worm_proto_*` in one migration with a matching drop
    script;
  - reuse the existing auth middleware as is — no changes to shared auth.
- **Two small edits to existing worm code, flagged:** (1) the recommender
  returns 5 verified finds instead of 1; (2) record real Anthropic `usage`
  per dig for cost measurement (§7). Everything else is new files.
- Teardown = run the drop script, delete both branches.

## 6. Build order (Claude builds)

1. **Cost baseline** — before building, log real token usage and dollars per dig
   on staging; run ~50 digs across thin/rich profiles. Gives the number §7 needs.
2. **Five finds** — recommender returns 5 (same dig, wider judge shortlist,
   one verification pass each); scheduler + push unchanged; home reveal shows 5
   cards; react/save; replacement at next drop.
3. **Accounts** — Sign in with Apple → existing auth; handle claim; link
   device id → user.
4. **Post one** — post a find + take; one/day constraint; your profile history.
5. **Follow + feed** — follow/unfollow, feed of today's posts, profile pages,
   "most-saved today" slot.
6. **Safety floor** — report, block, admin hide.
7. **TestFlight** — small cohort (size limited by the Spotify allowlist, §8),
   measure against §9 for 4 weeks.

Each step ships to TestFlight on its own, so the ritual can be tested before
the social layer exists.

## 7. Costs → pricing (pricing in the FAQ is a placeholder)

The dig uses Haiku, Sonnet and Opus at different stages and today budgets with
a rough per-call estimate — no real spend is recorded. Plan:

- Measure **$/dig** (step 1), then **$/user/month** = $/dig × drops per month
  (+ re-digs on failure). Five finds should cost close to one dig, since the pool
  is already built — verify.
- From that, set the free limit (5 finds/day is a hypothesis) and decide Plus
  pricing for v1.5. Levers if too high: cheaper models per stage, smaller
  rounds, caching shared enrichment, shorter trail prose.
- Output: a short cost table in `DECISIONS.md`.

## 8. Risks

- **Spotify API limits.** Dig search, catalog verification and headless sync
  all run on Spotify. Apps in development mode are capped at a small user
  allowlist, which caps the TestFlight cohort. Wider launch needs either
  Spotify extended quota or moving verification to Apple Music's catalog.
- **Press/FAQ claims ahead of the build.** Verified cultural graph, Wikimedia
  fame ceiling, TIDAL/Deezer, chat/`/aux`/Shazam, contacts-only-for-friends —
  updated copy below; the press release's chat lines also need trimming.
- **Empty feed.** Small cohort means few posts; "most-saved today" mitigates.
- **Moderation.** Takes are free text; the safety floor is mandatory before any
  external TestFlight.

## 9. Success (prototype read, from the business FAQ)

Opens finds 4+ days/week · % of daily actives who post · curators followed by
day 30 · day-30 retention · wrong-credit/connection flags. Plus and invite-link
metrics wait for v1.5 / share pages.

## 10. Open questions

- Is the chat thread (release: "texts like a friend") v1.5 or later?
