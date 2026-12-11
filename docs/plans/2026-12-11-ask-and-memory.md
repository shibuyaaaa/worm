# Worm — plan: "+" that does things, and memory that changes the digs

> Status: **in progress** (2026-12-11). Steps run in order; each ships on its own.
> `docs/vision.md` stays the source of truth for tone and the anti-slop bar.
> Decisions land in `DECISIONS.md` as each step ships.

## Goal

Whatever someone tells Worm through "+" should do one of two things, visibly:

1. **Get them something now** — a playlist, a track, an artist, an album, or a
   new side of their taste to grow into.
2. **Change what Worm brings them from now on**, and say what it took from it.

Today neither holds. `/worm/ask` isn't in production (PR #374 is open, prod
returns 404), so every ask in the shipped build falls back to "couldn't dig for
that right now, but i'll remember it". And what Worm "remembers" is one
paragraph of notes, saves and removals, kept only on the phone, that reaches
the dig as background prose under "for context" and that nothing enforces.

## Where things stand

| piece | today |
|---|---|
| "+" | `WormNoteSheet` → `POST /worm/ask` (unmerged) → playlist / find (5 tracks) / note |
| memory | `WormMemory` on the phone: notes (newest 30), saves (40), removals (60) |
| how the dig reads it | the "memory" text slice, appended under "their whole taste, for context", below the facet; only the shortlist and rank models see it |
| enforced in code | nothing; the only filter is "not picked in the last 30 days" |
| facets | read text slices only when rewritten (artist fingerprint change, and a week old) |
| durability | uninstall or a new phone loses it all |
| visible effect | none |

## The steps, in order

### 1. Ship `/ask` (PR #374)

- **What:** merge #374 as is; the deploy is automatic.
- **Why first:** the TestFlight build calls it; every ask fails without it.
- **Done when:** `POST /worm/ask` answers in production and a "find me…" ask
  adds tracks to the finds on a phone.

### 2. "find": a track, an artist or an album, right now

They ask Worm to go and get something: "find me an album for a sunday
morning", "an artist like khruangbin but older", "one perfect song for the
drive home", or a thing they name ("find me blue lines").

- **Reading the ask:** `find` gets a `target`: `tracks` (today's "find me more
  of…", five tracks), `track` (one), `artist` or `album`. Plus `named`: true
  when they named a specific thing, so Worm fetches exactly that and skips the
  "nothing you already know" filter.
- **Catalog only, as always:** the model writes searches; Spotify decides what
  exists; the model picks by index.
  - artist: artist search → one artist new to them → three of their songs
    as a way in (track search `artist:"…"`), best entry point first.
  - album: album search (no singles) → one album → its tracks → the three
    standout songs, picked by index.
- **Response:** `subject: { type, name, artist?, imageUrl, spotifyUrl, why }`
  next to `tracks`. Old apps ignore `subject` and just get the songs.
- **App:** an asked-for batch with a subject shows it as a header card (photo
  or cover, "an artist" / "an album", the why, open in Spotify), then the
  songs. Stored on `DeliveredBatch` as optional fields, so saved finds decode.
- **Cost:** two Flash calls and up to ~10 searches, same as today's find.

### 3. "facet": a side of them to grow into

"i want to get into disco funk", "teach me jazz", "i want more of the
dancey side of me".

- **Writing it:** one facet, same shape as the others (name, summary, identity,
  dimensions, lineage, explore), written as **the way in from who they already
  are**: what in what they love already points there, and which corner of it
  will feel like theirs first. Flash (~5-10s) so it fits inside the ask; the
  rest of the facets stay on Pro.
- **Keeping it:** stored with their facets, marked `askedFor` (what they said).
  Asked facets survive facet rewrites; at most three at once (a fourth drops
  the oldest); asking for the same side again replaces it.
- **Digging for it:** it has never been dug, so `nextFacet` picks it for the
  very next daily dig; after that it rotates with the others.
- **Payoff now:** five tracks from it right away, in the finds as "getting
  into …", and the reply names the new side: "ok. 'the night-shift dancer' is
  one of yours now. here's a start, more in your digs".
- **App:** the batch header shows the side's name; finds dug for it later
  carry the same name, as every facet pick already does.

### 4. Memory on the server, typed

Every ask is already read by a model; it also says what kind of thing it is,
and that's what gets remembered.

| kind | example | kept as |
|---|---|---|
| request | "rainy day playlist" | answered once; doesn't steer later digs |
| find / facet | steps 2 and 3 | answered once; facet lives in the facets |
| rule | "no live versions", "no more coldplay" | structured: `avoidArtists`, `avoidTerms` |
| preference | "less sad stuff", "more horns" | a standing instruction, in their words |
| fact | "i run in the mornings", "i play guitar" | a fact about them |
| correction | "i don't actually like radiohead" | a fact, plus a facet rewrite |

- **Table:** `worm_memory` (migration 158): `device_id`, `kind`, `text` (what
  they said), `summary` (what Worm took), `data` jsonb (rule fields),
  `created_at`, `retired_at`. Append-only; retiring sets `retired_at`.
- **Saves and removals** become rows too (`save`, `remove`, with the track), sent
  by the app as they happen, instead of riding the profile upload.
- **Newest wins:** the classifier sees their active preferences and rules and
  returns `retires: [ids]` for anything the new one contradicts.
- **Routes:** `GET /worm/memory` (active rows), `DELETE /worm/memory/:id`.
- **Moving over:** the app sends its local notes, saves and removals once
  (`POST /worm/memory/import`), then reads memory from the server. The
  "memory" text slice stays until every build in use has moved.
- **Done when:** reinstalling the app keeps everything Worm was told.
- **Needs:** the migration run against production before the deploy (it's
  additive, so it can go first).

### 5. Memory in the dig

Each kind steers the part of the dig it belongs to, in code where it can be:

- **rules → filters, in code:** avoided artists and terms are dropped from the
  pool before any model ranks it, like the novelty filter.
- **preferences → the top of the brief:** "Standing instructions from them"
  above the facet, not under "for context".
- **facts → facets and blurbs:** facets read them; a blurb may use one when
  it's the real reason ("for your morning runs").
- **corrections → rewrite the facets now**, skipping the weekly wait.
- **saves → seeds:** a saved find becomes a seed (boosted), and credits the
  facet it was dug for; facets with saves come round more often.
- **removals → mutes:** two removed finds by one artist mutes the artist;
  most removals landing on one facet thins that facet's turns.
- **Done when:** a test dig with a rule and a preference shows the rule
  enforced in the pool and the preference at the top of the brief.

### 6. Show what it took

- **The reply says what Worm took**, from `summary`: "got it: no live versions
  from now on", "noted, you run in the mornings".
- **Blurbs cite it** when a pick is there because of something they said:
  "you said less sad, so this is the hopeful side of …". The blurb writer gets
  the memory rows that shaped the dig.
- **"what worm remembers":** a list in the app (from `GET /worm/memory`),
  grouped by kind, swipe to forget.
- **Done when:** someone can see, for any note, what Worm did with it.

## Order, and why

1 is broken in production. 2 and 3 are what people will try first in "+", and
depend only on 1. 4 is the base for 5 and 6: without typed, server-side
memory, rules can't be enforced and Worm can't say what it took. 5 changes
the picks the most, so it comes before 6, which is the visible half.

## Open questions

- **Asked facets vs. found facets in rotation:** should an asked facet come
  round more often for its first week ("start bringing more of that")? Default:
  no, it goes next and then takes normal turns.
- **Rules with no end:** "no christmas music" in January? Default: rules last
  until retired or forgotten.
- **Memory per person or per device:** everything is per device today; a new
  phone is a new person. Out of scope here.

## Not doing

- No chat. "+" stays one message in, one answer back.
- No editing memory in place; forget it and say it again.
- Worm never writes to Spotify from the server; playlists stay app-made.
