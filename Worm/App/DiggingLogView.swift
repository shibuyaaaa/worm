import SwiftUI
import UIKit

// The lo-fi "digging" terminal that fills the waiting screen from the bottom up:
// timestamped log lines of what the worm is browsing, plus the odd framed page
// screenshot popping in like an iframe it cracked open. See
// docs/digging-log-spec.md. The timeline is a deterministic function of real
// wall-clock time since the dig began, so reopening after hours looks like it's
// genuinely been digging the whole time — not a loop.

// MARK: - Model

enum DigLane {
    case library, forums, reference, video, records, output, fault
}

struct DigStep {
    let offset: Double        // seconds from the burst start
    let lane: DigLane
    let verb: String          // uppercase, colored by family
    let desc: String          // uppercase description (may contain `artifact`)
    let artifact: String?     // bold + underlined payload word inside `desc`
    let shot: String?         // screenshot key (see DiggingLog.sites), or nil
}

struct DigJourney {
    let title: String
    let steps: [DigStep]
}

/// A scheduled log line at an absolute time.
struct DigEntry: Identifiable {
    let id: Int
    let threadID: Int
    let threadTitle: String
    let date: Date
    let step: DigStep
}

private struct DigThread: Identifiable {
    let id: Int
    let title: String
    var entries: [DigEntry]
}

private enum DigScrollTarget: Hashable {
    case thread(Int)
    case entry(Int)
}

private struct DigBottomPositionKey: PreferenceKey {
    static let defaultValue = CGFloat.infinity
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct DigTopPositionKey: PreferenceKey {
    static let defaultValue = CGFloat.infinity
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct DigLatestThreadHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct DigLatestThreadTopKey: PreferenceKey {
    static let defaultValue = CGFloat.infinity
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// The bounds of the underlined description text on the row currently being
/// viewed — so the beam can point at (and follow) that exact text.
private struct ViewedTextAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - Content + palette

enum DiggingLog {
    static let ink   = Color(red: 0.078, green: 0.078, blue: 0.086)
    static let paper = Color(red: 0.97, green: 0.96, blue: 0.93)

    /// Screenshot metadata → a fake browser chrome url + a page title. If a bundled
    /// image asset named the same as the key exists, the iframe shows it instead of
    /// the mock page.
    // Real pages, one per screenshot key. Drop a capture into Assets.xcassets named
    // exactly the key and the iframe shows it; otherwise a mock page uses url+title.
    // See docs/digging-journeys/digging-mockup-stories.md.
    static let sites: [String: (url: String, title: String)] = [
        "discogs-arcs":          ("discogs.com/master/878441", "The Arcs — Yours, Dreamily,"),
        "genius-maskoff":        ("genius.com/Future-mask-off-lyrics", "Mask Off — credits"),
        "wiki-nahwc":            ("en.wikipedia.org/wiki/Not_All_Heroes_Wear_Capes", "Not All Heroes Wear Capes"),
        "wiki-armagideon":       ("en.wikipedia.org/wiki/Armagideon_Time", "Armagideon Time"),
        "discogs-realrock":      ("discogs.com/search?q=sound+dimension+real+rock", "Sound Dimension — Real Rock"),
        "whosampled-realrock":   ("whosampled.com/sample/17272", "Armagideon Time ← Real Rock"),
        "discogs-aphex":         ("discogs.com/artist/45-Aphex-Twin", "Aphex Twin — aliases"),
        "archive-user18081971":  ("archive.org/details/aphex_twin_user18081971", "user18081971 · 230 tracks"),
        "wiki-humbleandkind":    ("en.wikipedia.org/wiki/Humble_and_Kind", "Humble and Kind"),
        "wiki-birdrifle":        ("en.wikipedia.org/wiki/The_Bird_%26_the_Rifle", "The Bird & the Rifle"),
        "whosampled-hungup":     ("whosampled.com/sample/2521", "Hung Up ← Gimme! Gimme! Gimme!"),
        "wiki-rebajada":         ("en.wikipedia.org/wiki/Rebajada", "Rebajada"),
        "yt-duenez":             ("youtube.com/watch?v=NWj8HQAgo6g", "Sonido Dueñez — rebajada mix"),
        "bandcamp-convulse":     ("convulserecords.bandcamp.com", "Convulse Records"),
        "bandcamp-shocktherapy": ("convulserecords.bandcamp.com/album/shock-therapy", "Gel / Cold Brats — Shock Therapy"),
        "wiki-otiswhisky":       ("en.wikipedia.org/wiki/In_Person_at_the_Whisky_a_Go_Go", "In Person at the Whisky a Go Go"),
        "discogs-otiswhisky":    ("discogs.com/search?q=otis+redding+whisky", "Otis Redding — Whisky (1968)"),
        "rym-sault":             ("rateyourmusic.com/artist/sault", "SAULT"),
        "pitchfork-sault":       ("pitchfork.com/news/sault-release-surprise-album-acts-of-faith-as-free-download", "SAULT release 5 new albums"),
        "wiki-goldberg1981":     ("en.wikipedia.org/wiki/Bach:_The_Goldberg_Variations_(1981_album)", "The Goldberg Variations (1981)"),
        "discogs-bargain":       ("discogs.com/sell/list", "Funk / Soul · price ascending"),
        "bandcamp-numeroprix":   ("numerogroup.com/products/eccentric-soul-the-prix-label", "Eccentric Soul: The Prix Label"),
        "credits-elcamino":      ("allmusic.com/album/el-camino-mw0002243314/credits", "El Camino — credits"),
        "wiki-realrock":         ("en.wikipedia.org/wiki/Real_Rock", "Real Rock — Sound Dimension"),
        "bandcamp-demos":        ("bandcamp.com/tag/hardcore?tab=all_releases", "Hardcore demos — name your price"),
        "discogs-goldberg1981":  ("discogs.com/search?q=glenn+gould+goldberg+variations+1981", "Glenn Gould — The Goldberg Variations (1981)"),
    ]

    private static func st(_ o: Double, _ l: DigLane, _ v: String, _ d: String,
                           _ a: String? = nil, _ s: String? = nil) -> DigStep {
        DigStep(offset: o, lane: l, verb: v, desc: d, artifact: a, shot: s)
    }

    // MARK: The canonical dig stories. Each follows a hero-journey pattern using
    // real records/credits/pages, so the log + screenshots read as a genuine dig.
    // See docs/digging-journeys/digging-mockup-stories.md.
    static let journeys: [DigJourney] = [
        // S01 — The Producer's Other Door (Black Keys → Danger Mouse → The Arcs).
        DigJourney(title: "The producer's other door", steps: [
            st(0,   .library,   "PROCESS",      "EL CAMINO: 41 PLAYS LOGGED"),
            st(5,   .reference, "READING",      "EL CAMINO CREDIT SHEET", "CREDIT", "credits-elcamino"),
            st(19,  .reference, "FINDING",      "PRODUCER: DANGER MOUSE"),
            st(42,  .reference, "TRACING",      "AUERBACH SIDE PROJECTS"),
            st(74,  .records,   "BROWSING",     "THE ARCS, DISCOGS", nil, "discogs-arcs"),
            st(262, .video,     "LISTENING",    "OUTTA MY MIND (2015)"),
            st(430, .output,    "SAVING",       "YOURS, DREAMILY, FULL LP"),
            st(447, .output,    "SYNTHESIZING", "VERDICT: SAME VOICE, NEW DOOR", "VERDICT"),
        ]),
        // S02 — If Young Metro Don't Trust You (Future → Metro Boomin).
        DigJourney(title: "Young Metro's solo trail", steps: [
            st(0,   .library,   "PROCESS",      "MASK OFF x30 THIS MONTH"),
            st(6,   .reference, "READING",      "GENIUS CREDITS: MASK OFF", "CREDIT", "genius-maskoff"),
            st(24,  .reference, "TRACING",      "METRO BOOMIN SOLO RUN"),
            st(51,  .records,   "BROWSING",     "NOT ALL HEROES WEAR CAPES", nil, "wiki-nahwc"),
            st(205, .video,     "LISTENING",    "10 FREAKY GIRLS, 21 SAVAGE"),
            st(344, .video,     "LISTENING",    "SUPERHERO FT. FUTURE"),
            st(401, .output,    "EXTRACTING",   "PRODUCER CHAIN, 3 NODES"),
            st(415, .output,    "RANKING",      "CREDIT LINE > TRACKLIST", "CREDIT"),
        ]),
        // S03 — 387 Versions Deep (Clash → Willie Williams → Real Rock riddim).
        DigJourney(title: "387 versions deep", steps: [
            st(0,   .library,   "PROCESS",      "CLASH B-SIDES ON REPEAT"),
            st(7,   .reference, "READING",      "ARMAGIDEON TIME, ORIGINS", nil, "wiki-armagideon"),
            st(26,  .reference, "TRACING",      "RIDDIM: REAL ROCK, 1967", "RIDDIM", "wiki-realrock"),
            st(63,  .records,   "BROWSING",     "SOUND DIMENSION 7-INCH", nil, "discogs-realrock"),
            st(231, .video,     "LISTENING",    "WILLIE WILLIAMS, 1979 CUT"),
            st(305, .records,   "COMPARING",    "387 VERSIONS ON RECORD", "VERSION", "whosampled-realrock"),
            st(349, .output,    "SAVING",       "REAL ROCK FAMILY TREE"),
            st(361, .output,    "RANKING",      "ONE RIDDIM, PICK THREE", "RIDDIM"),
        ]),
        // S04 — The Man With 20 Names (Aphex Twin aliases). Holds the one joke.
        DigJourney(title: "The man with 20 names", steps: [
            st(0,   .library,   "PROCESS",      "SAW 85-92, EVERY NIGHT"),
            st(8,   .reference, "READING",      "RDJ ALIAS LIST, 20+ NAMES", "ALIAS", "discogs-aphex"),
            st(33,  .records,   "BROWSING",     "POLYGON WINDOW, WARP 1993"),
            st(158, .video,     "LISTENING",    "QUOTH, SINE WAVES LP"),
            st(262, .forums,    "READING",      "RDJ INTERVIEW, MOSTLY LIES"),
            st(291, .records,   "BROWSING",     "THE TUSS: RUSHUP EDGE"),
            st(337, .records,   "CRAWLING",     "USER18081971, 230 TRACKS", nil, "archive-user18081971"),
            st(420, .output,    "SAVING",       "ALIAS TREE COMPLETE", "ALIAS"),
            st(438, .output,    "SYNTHESIZING", "SAME HANDS, NEW NAMES"),
        ]),
        // S05 — Who Wrote That (Tim McGraw → Lori McKenna).
        DigJourney(title: "Who wrote that", steps: [
            st(0,   .library,   "PROCESS",      "HUMBLE AND KIND, 14 PLAYS"),
            st(5,   .reference, "READING",      "SOLE WRITER: LORI McKENNA", nil, "wiki-humbleandkind"),
            st(23,  .reference, "TRACING",      "ALSO WROTE: GIRL CRUSH"),
            st(58,  .records,   "BROWSING",     "THE BIRD & THE RIFLE, 2016", nil, "wiki-birdrifle"),
            st(214, .video,     "LISTENING",    "WRECK YOU, TRACK ONE"),
            st(388, .video,     "LISTENING",    "HER OWN HUMBLE AND KIND"),
            st(421, .output,    "EXTRACTING",   "THE WRITER'S OWN VERSION", "VERSION"),
            st(436, .output,    "SYNTHESIZING", "SHADOW STEPS FORWARD"),
        ]),
        // S06 — Where the Riff Came From (Madonna → ABBA).
        DigJourney(title: "Where the riff came from", steps: [
            st(0,   .library,   "PROCESS",      "HUNG UP, TOP TRACK 2 YRS"),
            st(4,   .records,   "TRACING",      "WHOSAMPLED: HUNG UP", nil, "whosampled-hungup"),
            st(21,  .reference, "READING",      "GIMME! GIMME! GIMME! 1979"),
            st(47,  .video,     "LISTENING",    "ABBA SYNTH LINE AT 0:12"),
            st(176, .records,   "CRAWLING",     "WHO ELSE PULLED THIS RIFF"),
            st(243, .output,    "SAVING",       "SOURCE DNA, ONE SAMPLE", "SAMPLE"),
            st(259, .output,    "RANKING",      "THE ORIGINAL STILL WINS"),
        ]),
        // S07 — Slower Hits Harder (cumbia rebajada, Monterrey).
        DigJourney(title: "Slower hits harder", steps: [
            st(0,   .library,   "PROCESS",      "CUMBIA CREEPING INTO MIX"),
            st(9,   .reference, "READING",      "REBAJADA: THE SLOW GENRE", "GENRE", "wiki-rebajada"),
            st(44,  .reference, "TRACING",      "COLOMBIA TO MONTERREY"),
            st(96,  .forums,    "FINDING",      "SONIDO DUEÑEZ, NAMED TWICE"),
            st(138, .video,     "WATCHING",     "DUEÑEZ CASSETTE MIX", nil, "yt-duenez"),
            st(402, .output,    "EXTRACTING",   "45s DRAGGED DOWN TO 33"),
            st(425, .output,    "SAVING",       "REBAJADA GENRE NODE", "GENRE"),
            st(441, .output,    "SYNTHESIZING", "SLOWER HITS HARDER"),
        ]),
        // S08 — Seven Inches of Therapy (Convulse split & demo).
        DigJourney(title: "Seven inches of therapy", steps: [
            st(0,   .library,   "PROCESS",      "HARDCORE SPIKE, 2AM PLAYS"),
            st(6,   .records,   "BROWSING",     "CONVULSE RECORDS BANDCAMP", nil, "bandcamp-convulse"),
            st(38,  .records,   "FINDING",      "GEL / COLD BRATS SPLIT", nil, "bandcamp-shocktherapy"),
            st(121, .video,     "LISTENING",    "SHOCK THERAPY, GEL SIDE"),
            st(254, .records,   "CRAWLING",     "DEMO TAPES, NAME-YR-PRICE", "DEMO", "bandcamp-demos"),
            st(291, .forums,    "READING",      "R/HARDCORE DEMO ROUNDUP"),
            st(333, .output,    "SAVING",       "SPLIT + DEMO SHORTLIST", "DEMO"),
            st(351, .output,    "RANKING",      "DIY BEATS POLISH"),
        ]),
        // S09 — The Whisky, April '66 (Otis Redding live).
        DigJourney(title: "The Whisky, April '66", steps: [
            st(0,   .library,   "PROCESS",      "OTIS: STUDIO CUTS ONLY"),
            st(8,   .reference, "READING",      "WHISKY A GO GO, APR 1966", nil, "wiki-otiswhisky"),
            st(32,  .records,   "BROWSING",     "1968 ATCO PRESSING", "PRESSING", "discogs-otiswhisky"),
            st(187, .video,     "LISTENING",    "MR. PITIFUL, LIVE TAKE"),
            st(414, .video,     "LISTENING",    "CROWD LOUD ON RESPECT"),
            st(452, .output,    "EXTRACTING",   "LIVE VERSION > STUDIO", "VERSION"),
            st(468, .output,    "SYNTHESIZING", "THE ROOM IS THE POINT"),
        ]),
        // S10 — Password: godislove (SAULT anonymous drop).
        DigJourney(title: "Password: godislove", steps: [
            st(0,   .forums,    "FINDING",      "SAULT DROP THREAD, RYM", nil, "rym-sault"),
            st(16,  .reference, "READING",      "5 ALBUMS, 5 DAYS, LOCKED", nil, "pitchfork-sault"),
            st(42,  .reference, "FINDING",      "PASSWORD WAS GODISLOVE"),
            st(71,  .records,   "BROWSING",     "FOREVER LIVING ORIGINALS"),
            st(204, .video,     "LISTENING",    "UNTITLED (GOD), DISC 5"),
            st(396, .output,    "SAVING",       "NO-NAME DISCOGRAPHY MAP"),
            st(417, .output,    "SYNTHESIZING", "VERDICT: FACELESS, FLAWLESS", "VERDICT"),
        ]),
        // S11 — Two Lives, One Score (Gould's two Goldbergs).
        DigJourney(title: "Two lives, one score", steps: [
            st(0,   .library,   "PROCESS",      "GOLDBERGS: WHICH GOULD?"),
            st(11,  .reference, "READING",      "1955 VS 1981, THE DEBATE", nil, "wiki-goldberg1981"),
            st(46,  .video,     "LISTENING",    "ARIA, 1955: RUNS 1:53"),
            st(173, .video,     "LISTENING",    "ARIA, 1981: RUNS 3:05"),
            st(301, .forums,    "COMPARING",    "R/CLASSICALMUSIC TAKES"),
            st(342, .records,   "BROWSING",     "1981 EARLY DIGITAL PRESSING", "PRESSING", "discogs-goldberg1981"),
            st(384, .output,    "EXTRACTING",   "TWO LIVES, ONE SCORE"),
            st(405, .output,    "RANKING",      "1981 VERSION FOR TONIGHT", "VERSION"),
        ]),
        // S12 — The Dollar Reel (Prix Records / Penny & the Quarters).
        DigJourney(title: "The dollar reel", steps: [
            st(0,   .forums,    "FINDING",      "DOLLAR-BIN THREAD, R/VINYL"),
            st(27,  .records,   "CRAWLING",     "DISCOGS UNDER $5, SOUL", nil, "discogs-bargain"),
            st(94,  .records,   "FINDING",      "PRIX RECORDS, COLUMBUS OH"),
            st(133, .reference, "READING",      "PENNY & THE QUARTERS STORY"),
            st(297, .video,     "LISTENING",    "YOU AND ME, ONE TAKE"),
            st(341, .records,   "BROWSING",     "ECCENTRIC SOUL: PRIX", nil, "bandcamp-numeroprix"),
            st(383, .output,    "SAVING",       "A $1 REEL, PRICELESS DEMO", "DEMO"),
            st(401, .output,    "RANKING",      "CHEAP RISK PAID OFF"),
        ]),
    ]

    /// The closing climax burst — same every dig, lands ~2 min before delivery and
    /// resolves the search into the result the notification promises.
    static let closingJourney = DigJourney(title: "Narrowing the final trail", steps: [
        st(0,   .output, "SYNTHESIZING", "FOLDING TRAILS INTO TASTE", "TASTE"),
        st(34,  .output, "RANKING",      "40 CANDIDATES DOWN TO 9"),
        st(79,  .output, "SKIPPING",     "6 TOO CLOSE TO KNOWN PLAYS"),
        st(112, .output, "SAVING",       "PICKED 3 SONGS. VERDICT IN", "VERDICT"),
    ])
}

// MARK: - Seeded RNG (stable per dig-start, avalanched for nearby timestamps)

struct DigRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) {
        // Raw Date seeds differ by tiny amounts. Feeding those straight into an
        // xorshift leaves the high bits nearly empty, which made Int.random's
        // first 0..<12 draw resolve to journey zero over and over. SplitMix's
        // avalanche gives adjacent dig starts unrelated first draws.
        var mixed = seed &+ 0x9E3779B97F4A7C15
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58476D1CE4E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D049BB133111EB
        state = mixed ^ (mixed >> 31)
        if state == 0 { state = 0x9E3779B97F4A7C15 }
    }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

// MARK: - View

struct DiggingLogView: View {
    let deliveryHour: Int
    let deliveryMinute: Int
    /// Preview-only: compress the t
    /// imeline ~20× and stream continuously, so the
    /// whole system (rows, colors, cursor, iframes, connectors) is visible fast.
    var previewFast: Bool = false
    var onHeaderUnderlapChange: (Bool) -> Void = { _ in }

    @AppStorage(NodeProgression.deliveryTestDeadlineKey) private var deliveryTestDeadlineRaw: Double = 0

    @State private var entries: [DigEntry] = []
    /// The terminal follows output until the person starts reading earlier work.
    @State private var followsLatest = true
    @State private var currentThreadID: Int?
    @State private var contentVisible = false
    @State private var contentPresentationTask: Task<Void, Never>?
    @State private var latestThreadHeight: CGFloat = 0
    @State private var scrollGestureActive = false
    @State private var boundaryCorrectionInFlight = false
    /// This visual trace belongs to the current Home session. It deliberately
    /// starts empty every time Home mounts; persisted dig state is not replayed.
    @State private var sessionStartedAt: Date?

    var body: some View {
        GeometryReader { geo in
            let headerClearance: CGFloat = 54
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                content(
                    now: ctx.date,
                    viewportHeight: geo.size.height - headerClearance,
                    headerClearance: headerClearance
                )
            }
        }
        .background(DiggingLog.paper.ignoresSafeArea())
        .onAppear {
            contentPresentationTask?.cancel()
            contentVisible = false
            let start = Date()
            sessionStartedAt = start
            rebuild(startingAt: start)
            followsLatest = true
            contentPresentationTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    contentVisible = true
                }
            }
        }
        .onDisappear {
            contentPresentationTask?.cancel()
            contentPresentationTask = nil
        }
        .onChange(of: deliveryTestDeadlineRaw) { _, _ in
            rebuild(startingAt: sessionStartedAt ?? Date())
        }
    }

    private func content(now: Date, viewportHeight: CGFloat, headerClearance: CGFloat) -> some View {
        let shown = contentVisible ? entries.filter { $0.date <= now } : []
        let threads = threads(from: shown)

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 14) {
                    Color.clear
                        .frame(height: 0)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: DigTopPositionKey.self,
                                    value: proxy.frame(in: .named("dig-scroll")).minY
                                )
                            }
                        }

                    ForEach(Array(threads.enumerated()), id: \.element.id) { index, thread in
                        if index > 0 {
                            DigThreadSeparator()
                                .transition(.opacity)
                        }

                        DigThreadCard(thread: thread, isActive: index == threads.count - 1)
                            .id(DigScrollTarget.thread(thread.id))
                            .background {
                                if index == threads.count - 1 {
                                    GeometryReader { proxy in
                                        Color.clear
                                            .preference(
                                                key: DigLatestThreadHeightKey.self,
                                                value: proxy.size.height
                                            )
                                            .preference(
                                                key: DigLatestThreadTopKey.self,
                                                value: proxy.frame(in: .named("dig-scroll")).minY
                                            )
                                    }
                                }
                            }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: 1)
                            .background {
                                GeometryReader { proxy in
                                    Color.clear.preference(
                                        key: DigBottomPositionKey.self,
                                        value: proxy.frame(in: .named("dig-scroll")).maxY
                                    )
                                }
                            }

                        // Exactly enough tail to let the live bubble reach its
                        // snap line, but never scroll beyond it.
                        Color.clear
                            .frame(height: max(0, viewportHeight - latestThreadHeight - 14))
                    }
                }
                .padding(.horizontal, 19)
                .padding(.top, 8)
            }
            .coordinateSpace(name: "dig-scroll")
            .padding(.top, headerClearance)
            .onChange(of: shown.last?.id, initial: true) { _, newest in
                guard let latest = shown.last else { return }
                let startedNewThread = currentThreadID != latest.threadID
                currentThreadID = latest.threadID
                Haptics.impact(startedNewThread ? .medium : .light)
                guard followsLatest, let newest else { return }
                withAnimation(.easeInOut(duration: startedNewThread ? 0.48 : 0.36)) {
                    if startedNewThread {
                        proxy.scrollTo(DigScrollTarget.thread(latest.threadID), anchor: .top)
                    } else {
                        // No anchor means "reveal if needed" rather than forcing
                        // every new row to the bottom while the thread still fits.
                        proxy.scrollTo(DigScrollTarget.entry(newest))
                    }
                }
            }
            .onPreferenceChange(DigBottomPositionKey.self) { bottomY in
                if bottomY <= viewportHeight + 24 {
                    followsLatest = true
                }
            }
            .onPreferenceChange(DigTopPositionKey.self) { topY in
                onHeaderUnderlapChange(topY < 0)
            }
            .onPreferenceChange(DigLatestThreadHeightKey.self) { height in
                latestThreadHeight = height
            }
            .onPreferenceChange(DigLatestThreadTopKey.self) { top in
                guard top < -2,
                      !scrollGestureActive,
                      !boundaryCorrectionInFlight,
                      let currentThreadID else { return }
                boundaryCorrectionInFlight = true
                Haptics.tick(intensity: 0.45)
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                    proxy.scrollTo(DigScrollTarget.thread(currentThreadID), anchor: .top)
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(420))
                    boundaryCorrectionInFlight = false
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { _ in
                        if !scrollGestureActive {
                            scrollGestureActive = true
                            boundaryCorrectionInFlight = false
                            Haptics.impact(.soft)
                        }
                        followsLatest = false
                    }
                    .onEnded { _ in scrollGestureActive = false }
            )
            .animation(.spring(response: 0.46, dampingFraction: 0.86), value: shown.count)
            .animation(.spring(response: 0.40, dampingFraction: 0.88), value: latestThreadHeight)
        }
    }

    private func threads(from entries: [DigEntry]) -> [DigThread] {
        entries.reduce(into: []) { result, entry in
            if result.last?.id == entry.threadID {
                result[result.count - 1].entries.append(entry)
            } else {
                result.append(DigThread(
                    id: entry.threadID,
                    title: entry.threadTitle,
                    entries: [entry]
                ))
            }
        }
    }

    // MARK: - Timeline

    private func rebuild(startingAt sessionStart: Date) {
        currentThreadID = nil
        followsLatest = true
        if previewFast {
            entries = Self.previewSchedule()
            return
        }
        entries = Self.schedule(digStart: sessionStart, delivery: nextDelivery(from: sessionStart))
    }

    private func nextDelivery(from date: Date) -> Date {
        if deliveryTestDeadlineRaw > 0 {
            return Date(timeIntervalSinceReferenceDate: deliveryTestDeadlineRaw)
        }
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        comps.hour = deliveryHour
        comps.minute = deliveryMinute
        comps.second = 0
        let today = Calendar.current.date(from: comps) ?? date
        return today > date ? today : (Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today)
    }

    /// Build a deterministic research trace from the authored source journeys.
    /// A route takes time: a page opens, the worm reads/listens, then follows the
    /// next lead. We do not fill the gaps with generic "activity" lines.
    static func schedule(digStart: Date, delivery: Date) -> [DigEntry] {
        var out: [(Date, Int, String, DigStep)] = []
        let milliseconds = Int64((digStart.timeIntervalSinceReferenceDate * 1_000).rounded())
        var rng = DigRNG(seed: UInt64(bitPattern: milliseconds))

        let close = DiggingLog.closingJourney
        let closeLen = close.steps.last?.offset ?? 0
        let closeStart = delivery.addingTimeInterval(-(closeLen + 6))

        // The source stories are authored in research-time seconds. Keep their
        // pauses legible instead of compressing a whole investigation into a few
        // seconds; a fresh source event should feel consequential.
        let activityScale = 0.16
        var t = digStart
        var lastJourney = -1
        var journeyDeck: [Int] = []
        var guardCount = 0
        var threadID = 0
        while t < closeStart.addingTimeInterval(-20), guardCount < 400 {
            guardCount += 1
            if journeyDeck.isEmpty {
                journeyDeck = Array(DiggingLog.journeys.indices)
                journeyDeck.shuffle(using: &rng)
                if journeyDeck.count > 1, journeyDeck.first == lastJourney {
                    journeyDeck.swapAt(0, 1)
                }
            }
            let idx = journeyDeck.removeFirst()
            lastJourney = idx
            let j = DiggingLog.journeys[idx]
            append(journey: j, threadID: threadID, startingAt: t, scale: activityScale, into: &out)
            threadID += 1
            let dur = (j.steps.last?.offset ?? 0) * activityScale
            // A route closes before the next one starts. This is the natural
            // breathing room of research, not a fake idle state.
            let gap = Double.random(in: 6...18, using: &rng)
            t = t.addingTimeInterval(dur + gap)
        }

        // Closing climax, always, ending right at delivery.
        append(journey: close, threadID: threadID, startingAt: closeStart, scale: 1, into: &out)

        return out
            .filter { $0.0 <= delivery }
            .sorted { $0.0 < $1.0 }
            .enumerated()
            .map {
                DigEntry(
                    id: $0.offset,
                    threadID: $0.element.1,
                    threadTitle: $0.element.2,
                    date: $0.element.0,
                    step: $0.element.3
                )
            }
    }

    /// Every screenshot-backed route opens a source before the authored action
    /// reads it. This is deliberately specific to the page being shown, and gives
    /// the browser frame a proper cause-and-effect moment in the transcript.
    private static func append(
        journey: DigJourney,
        threadID: Int,
        startingAt start: Date,
        scale: Double,
        into output: inout [(Date, Int, String, DigStep)]
    ) {
        for (index, step) in journey.steps.enumerated() {
            let date = start.addingTimeInterval(step.offset * scale)
            let next = index < journey.steps.count - 1 ? journey.steps[index + 1] : nil
            if let shot = step.shot, let site = DiggingLog.sites[shot] {
                let host = site.url.split(separator: "/").first.map(String.init)?.uppercased() ?? "SOURCE"
                let opening = DigStep(
                    offset: 0,
                    lane: step.lane,
                    verb: "OPENING",
                    desc: "\(host) > \(site.title.uppercased())",
                    artifact: nil,
                    shot: nil
                )
                let openingLead = max(0.25, min(1.4, scale * 3))
                output.append((date.addingTimeInterval(-openingLead), threadID, journey.title, opening))
            }
            output.append((date, threadID, journey.title, expanded(step, next: next, ordinal: index)))

            // Long source reads have a visible, route-specific reasoning step:
            // the exact lead being tested against the next named source.
            guard let next else { continue }
            let authoredGap = next.offset - step.offset
            guard authoredGap >= 55 else { continue }
            let gap = authoredGap * scale
            let connection = DigStep(
                offset: 0,
                lane: .output,
                verb: "LINKING",
                desc: "\(step.desc) > \(next.desc) > TESTING CONNECTION",
                artifact: nil,
                shot: nil
            )
            output.append((date.addingTimeInterval(gap * 0.52), threadID, journey.title, connection))
        }
    }

    /// Turn terse authored beats into a readable research trail. The continuation
    /// is journey-specific—the next real lead—not generic filler, so most lines
    /// explain both what just happened and where the worm is going next.
    private static func expanded(_ step: DigStep, next: DigStep?, ordinal: Int) -> DigStep {
        let continuation: String
        if let next {
            switch step.verb {
            case "PROCESS":
                continuation = "STARTING WITH \(next.desc)"
            case "READING":
                continuation = "PULLING A LEAD TOWARD \(next.desc)"
            case "TRACING":
                continuation = "NEXT STOP: \(next.desc)"
            case "BROWSING", "CRAWLING":
                continuation = "RELATED HIT: \(next.desc)"
            case "LISTENING", "WATCHING":
                continuation = "CHECKING AGAINST \(next.desc)"
            case "FINDING":
                continuation = "LEAD OPENS \(next.desc)"
            case "COMPARING":
                continuation = "MATCHING AGAINST \(next.desc)"
            case "SAVING", "EXTRACTING":
                continuation = "QUEUED BEFORE \(next.desc)"
            case "RANKING", "SYNTHESIZING", "SKIPPING":
                continuation = "NEXT PASS: \(next.desc)"
            default:
                let labels = ["NEXT", "FOLLOWING", "CROSS-CHECKING"]
                continuation = "\(labels[ordinal % labels.count]): \(next.desc)"
            }
        } else {
            let endings = [
                "ROUTE CLOSED; NOTE SAVED",
                "SOURCE TRAIL COMPLETE",
                "EVIDENCE ADDED TO THE DIG"
            ]
            continuation = endings[ordinal % endings.count]
        }

        return DigStep(
            offset: step.offset,
            lane: step.lane,
            verb: step.verb,
            desc: "\(step.desc) > \(continuation)",
            artifact: step.artifact,
            shot: step.shot
        )
    }

    /// A deliberately paced preview stream. It starts with an in-progress source
    /// route so the Home canvas opens on real evidence and a visible browser frame.
    static func previewSchedule() -> [DigEntry] {
        let now = Date()
        var out: [(Date, Int, String, DigStep)] = []
        var rng = DigRNG(seed: 20_240_607)
        var t = now.addingTimeInterval(-16)
        let scale = 0.05
        let gap = 2.0
        var last = -1
        var journeyDeck: [Int] = []
        for threadID in 0..<120 {
            if journeyDeck.isEmpty {
                journeyDeck = Array(DiggingLog.journeys.indices)
                journeyDeck.shuffle(using: &rng)
                if journeyDeck.count > 1, journeyDeck.first == last {
                    journeyDeck.swapAt(0, 1)
                }
            }
            let idx = journeyDeck.removeFirst()
            last = idx
            let j = DiggingLog.journeys[idx]
            append(journey: j, threadID: threadID, startingAt: t, scale: scale, into: &out)
            let burstLen = (j.steps.last?.offset ?? 0) * scale
            t = t.addingTimeInterval(burstLen + gap)
        }
        return out
            .sorted { $0.0 < $1.0 }
            .enumerated()
            .map {
                DigEntry(
                    id: $0.offset,
                    threadID: $0.element.1,
                    threadTitle: $0.element.2,
                    date: $0.element.0,
                    step: $0.element.3
                )
            }
    }

}

// MARK: - Thread cards

private struct DigThreadCard: View {
    let thread: DigThread
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(thread.title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(DiggingLog.ink.opacity(0.64))
                .lineLimit(2)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(thread.entries) { entry in
                    DigThreadLogRow(step: entry.step)
                        .id(DigScrollTarget.entry(entry.id))
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if isActive {
                DigWorkingDots()
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 21)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(red: 0.89, green: 0.88, blue: 0.83),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(DiggingLog.ink.opacity(0.30), lineWidth: 0.8)
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.88), value: thread.entries.count)
    }
}

private struct DigThreadLogRow: View {
    let step: DigStep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(displayVerb)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(verbColor)
                .frame(width: 84, alignment: .leading)

            Text(sentenceCasedDescription)
                .font(.system(size: 14, weight: .regular, design: .rounded))
                .foregroundStyle(DiggingLog.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sentenceCasedDescription: String {
        let lowercased = step.desc.lowercased()
        guard let first = lowercased.first else { return lowercased }
        return first.uppercased() + lowercased.dropFirst()
    }

    private var displayVerb: String {
        switch step.verb {
        case "SYNTHESIZING": "THINKING"
        case "RATE-LIMITED": "WAITING"
        case "EXTRACTING": "PULLING"
        case "CONNECTING": "LINKING"
        case "COMPARING": "CHECKING"
        default: step.verb
        }
    }

    /// Okabe-Ito-derived hues remain distinguishable for common color-vision
    /// deficiencies; the written verbs carry the meaning independently of color.
    private var verbColor: Color {
        switch step.lane {
        case .library:   Color(red: 0.00, green: 0.37, blue: 0.66)
        case .forums:    Color(red: 0.67, green: 0.27, blue: 0.52)
        case .reference: Color(red: 0.80, green: 0.25, blue: 0.08)
        case .video:     Color(red: 0.72, green: 0.43, blue: 0.00)
        case .records:   Color(red: 0.00, green: 0.48, blue: 0.35)
        case .output:    Color(red: 0.28, green: 0.31, blue: 0.40)
        case .fault:     Color(red: 0.70, green: 0.09, blue: 0.15)
        }
    }
}

private struct DigWorkingDots: View {
    var body: some View {
        TimelineView(.animation) { context in
            let phase = context.date.timeIntervalSinceReferenceDate * 3.2
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    let wave = (sin(phase - Double(index) * 0.85) + 1) / 2
                    Circle()
                        .fill(DiggingLog.ink.opacity(0.18 + wave * 0.42))
                        .frame(width: 6, height: 6)
                        .offset(y: -wave * 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("Still digging")
    }
}

private struct DigThreadSeparator: View {
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { _ in
                Circle()
                    .fill(DiggingLog.ink.opacity(0.16))
                    .frame(width: 7, height: 7)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 1)
        .accessibilityHidden(true)
    }
}

// MARK: - The iframe

/// A framed "page the worm cracked open." If a bundled image asset named `key`
/// exists it shows that real capture; otherwise a lo-fi mock page (browser chrome
/// + title + skeleton content), so the mechanic reads even before real captures
/// are dropped in.
private struct DigIframe: View {
    let key: String
    /// When the screenshot opened. Drives a smooth, per-frame page scroll (the
    /// worm scanning/reading the site) independent of the outer 1s log tick.
    var since: Date? = nil

    var body: some View {
        TimelineView(.animation) { ctx in
            let elapsed = since.map { ctx.date.timeIntervalSince($0) } ?? 0
            let scan = min(1, max(0, (elapsed - 0.4) / 9))
            page(scan: scan)
        }
    }

    private func page(scan: Double) -> some View {
        let meta = DiggingLog.sites[key]
        // Start a touch high (page top), drift down as it "reads."
        let panOffset = 20 - scan * 44
        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle().fill(Color.black.opacity(0.18)).frame(width: 6, height: 6)
                }
                Text(meta?.url ?? "")
                    .font(.system(size: 9, weight: .regular, design: .monospaced))
                    .foregroundColor(.black.opacity(0.5))
                    .lineLimit(1)
                    .padding(.leading, 4)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(Color(white: 0.9))

            Group {
                if let img = UIImage(named: key) {
                    Image(uiImage: img).resizable().scaledToFill().offset(y: panOffset)
                } else {
                    mockPage(title: meta?.title ?? "").offset(y: panOffset * 0.4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Color.black, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
    }

    private func mockPage(title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .serif))
                .foregroundColor(.black.opacity(0.82))
                .lineLimit(2)
            skeletonLine(0.9)
            skeletonLine(0.75)
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.black.opacity(0.08))
                .frame(height: 70)
                .overlay(
                    RoundedRectangle(cornerRadius: 3).stroke(Color.black.opacity(0.12), lineWidth: 1)
                )
            skeletonLine(0.85)
            skeletonLine(0.6)
            skeletonLine(0.8)
            skeletonLine(0.4)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
    }

    private func skeletonLine(_ widthFraction: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color.black.opacity(0.10))
            .frame(height: 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaleEffect(x: widthFraction, anchor: .leading)
    }
}

// MARK: - Previews

/// The full waiting screen: the countdown header over the streaming digging log,
/// timeline compressed so it's alive in the canvas.
#Preview("Waiting screen") {
    ZStack(alignment: .top) {
        DiggingLogView(deliveryHour: 20, deliveryMinute: 0, previewFast: true)
        Text("Digging: 21:04:38")
            .font(.system(size: 28, weight: .regular, design: .rounded))
            .monospacedDigit()
            .padding(.top, 76)

        HStack {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .frame(width: 42, height: 42)
                .background(DiggingLog.ink.opacity(0.10), in: Circle())
            Spacer()
        }
        .padding(.top, 66)
        .padding(.horizontal, 19)
    }
    .ignoresSafeArea()
}

/// Just the log, streaming fast — focus on rows, colors, cursor, iframes, connectors.
#Preview("Digging log — fast") {
    DiggingLogView(deliveryHour: 20, deliveryMinute: 0, previewFast: true)
}

/// Static tuner for the accessible action palette.
#Preview("Components") {
    DigComponentsPreview()
}

private struct DigComponentsPreview: View {
    private let samples: [DigStep] = [
        DigStep(offset: 0, lane: .library,   verb: "CONNECTING",   desc: "SCANNING SPOTIFY LIBRARY", artifact: nil, shot: nil),
        DigStep(offset: 0, lane: .forums,    verb: "BROWSING",     desc: "r/VINYLHEADS TOP OF WEEK", artifact: nil, shot: nil),
        DigStep(offset: 0, lane: .reference, verb: "FINDING",      desc: "SYNTHESIZING PROFILE", artifact: "PROFILE", shot: nil),
        DigStep(offset: 0, lane: .records,   verb: "EXTRACTING",   desc: "SAVING FAVOURITE GENRE", artifact: "GENRE", shot: nil),
        DigStep(offset: 0, lane: .video,     verb: "WATCHING",     desc: "WATCHING REVIEW", artifact: "REVIEW", shot: nil),
        DigStep(offset: 0, lane: .output,    verb: "RANKING",      desc: "RANKING 340 CANDIDATES", artifact: nil, shot: nil),
        DigStep(offset: 0, lane: .fault,     verb: "RATE-LIMITED", desc: "BACKING OFF 40s", artifact: nil, shot: nil),
    ]

    var body: some View {
        ZStack {
            DiggingLog.paper.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, step in
                    DigThreadLogRow(step: step)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
