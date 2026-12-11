import SwiftUI

// Worm's proof of work above the composer: what he's reading and listening to
// right now, one step at a time, with a thumbnail of the page. This is
// scripted filler, not the real dig (Aaron, 2026-12-11: "it's fine to fake
// screenshots / browsing for now, it should look like worm is doing a lot of
// work for you"). It's built from their own top artists, songs, albums and
// genres so it reads as research on them, and it's a pure function of the
// clock, so every view of it agrees. Replace with real dig events when the
// server can stream them.

/// Where Worm "is": the sites a deep digger goes, each drawn as a mock page.
enum ResearchSource: CaseIterable {
    case pitchfork, soundcloud, spotify, reddit, bandcamp, discogs, wikipedia, youtube, whosampled, rym, genius

    var host: String {
        switch self {
        case .pitchfork: "pitchfork.com"
        case .soundcloud: "soundcloud.com"
        case .spotify: "open.spotify.com"
        case .reddit: "reddit.com"
        case .bandcamp: "bandcamp.com"
        case .discogs: "discogs.com"
        case .wikipedia: "wikipedia.org"
        case .youtube: "youtube.com"
        case .whosampled: "whosampled.com"
        case .rym: "rateyourmusic.com"
        case .genius: "genius.com"
        }
    }

    /// The page's accent, for the mock thumbnail.
    var accent: Color {
        switch self {
        case .pitchfork: Color(red: 0.9, green: 0.16, blue: 0.2)
        case .soundcloud: Color(red: 1, green: 0.33, blue: 0)
        case .spotify: Color(red: 0.11, green: 0.73, blue: 0.33)
        case .reddit: Color(red: 1, green: 0.27, blue: 0)
        case .bandcamp: Color(red: 0.11, green: 0.63, blue: 0.76)
        case .discogs: Color(white: 0.12)
        case .wikipedia: Color(white: 0.55)
        case .youtube: Color(red: 0.93, green: 0.1, blue: 0.1)
        case .whosampled: Color(red: 0.16, green: 0.2, blue: 0.27)
        case .rym: Color(red: 0.18, green: 0.42, blue: 0.75)
        case .genius: Color(red: 1, green: 1, blue: 0.39)
        }
    }

    var isListening: Bool { self == .soundcloud || self == .youtube || self == .spotify }
}

struct ResearchStep: Equatable {
    let index: Int
    let source: ResearchSource?
    /// "reading pitchfork", "listening on soundcloud".
    let verb: String
    /// What exactly: "the review of in rainbows".
    let detail: String
}

/// What the script draws on: their music, from Spotify and Worm's finds.
struct ResearchSeeds: Equatable {
    var artists: [String] = []
    var tracks: [(title: String, artist: String)] = []
    var albums: [(title: String, artist: String)] = []
    var genres: [String] = []

    static func == (a: Self, b: Self) -> Bool {
        a.artists == b.artists && a.genres == b.genres
            && a.tracks.map(\.title) == b.tracks.map(\.title) && a.albums.map(\.title) == b.albums.map(\.title)
    }
}

enum ResearchScript {
    /// Seconds between steps. Every step since the dig began stays in the chat.
    static let stepSeconds = 9.0

    /// Every seventh beat Worm says something in his own words instead of a step.
    static func isRemark(_ index: Int) -> Bool { index % 7 == 0 }

    /// A first-person aside between steps, like a researcher thinking aloud.
    static func remark(index: Int, seeds: ResearchSeeds) -> String {
        var rng = SplitMix(seed: UInt64(truncatingIfNeeded: index) &* 0xD1B54A32D192ED03)
        let s = Picks(seeds: seeds, rng: &rng)
        let lines = [
            "i'll start with what you've had on repeat and work outward",
            "\(s.artist) keeps coming up. pulling on that thread",
            "that one's close, but too polished for you. moving on",
            "a few names in here i don't know yet. following them",
            "\(s.album) has more people behind it than the credits let on",
            "found a corner of \(s.genre) you haven't been near. listening closer",
            "nothing here you'd already know. good sign",
            "\(s.otherArtist) fans keep pointing at the same two records",
            "narrowing it down. keeping the ones with the most bite",
            "listened to that one twice. it holds up",
            "the second half of that record is where it gets good",
            "this one sounds like \(s.artist) on a worse budget. in a good way",
        ]
        return lines[Int(rng.next() % UInt64(lines.count))].lowercased()
    }

    static func index(at date: Date) -> Int { Int(date.timeIntervalSinceReferenceDate / stepSeconds) }

    static func step(at date: Date, seeds: ResearchSeeds) -> ResearchStep {
        step(index: index(at: date), seeds: seeds)
    }

    static func step(index: Int, seeds: ResearchSeeds) -> ResearchStep {
        var rng = SplitMix(seed: UInt64(truncatingIfNeeded: index) &* 0x9E3779B97F4A7C15)
        let s = Picks(seeds: seeds, rng: &rng)
        let pick = Int(rng.next() % UInt64(templates.count))
        let (source, verb, detail) = templates[pick](s, &rng)
        return ResearchStep(index: index, source: source, verb: verb, detail: detail.lowercased())
    }

    /// One random pick of each kind of thing, with fallbacks for a thin profile.
    private struct Picks {
        let artist: String, otherArtist: String, track: String, trackArtist: String
        let album: String, albumArtist: String, genre: String

        init(seeds: ResearchSeeds, rng: inout SplitMix) {
            func one<T>(_ xs: [T], _ fallback: T) -> T { xs.isEmpty ? fallback : xs[Int(rng.next() % UInt64(xs.count))] }
            artist = one(seeds.artists, "the artists you play most")
            otherArtist = one(seeds.artists, "someone you love")
            let t = one(seeds.tracks.map { ($0.title, $0.artist) }, ("your most played song", "you"))
            track = t.0; trackArtist = t.1
            let a = one(seeds.albums.map { ($0.title, $0.artist) }, ("the record you keep coming back to", "them"))
            album = a.0; albumArtist = a.1
            genre = one(seeds.genres, "deep cuts")
        }
    }

    private typealias Template = (Picks, inout SplitMix) -> (ResearchSource?, String, String)

    private static let templates: [Template] = [
        { s, r in (.pitchfork, "reading pitchfork", "the review of \(s.album)") },
        { s, r in (.pitchfork, "reading pitchfork", "best new music, back to \(2004 + Int(r.next() % 18))") },
        { s, r in (.soundcloud, "listening on soundcloud", "\(s.artist) live sets and b-sides") },
        { s, r in (.soundcloud, "listening on soundcloud", "a fan edit of \(s.track), \(1 + Int(r.next() % 9)),\(100 + Int(r.next() % 900)) plays") },
        { s, r in (.spotify, "listening on spotify", "\(s.album), front to back") },
        { s, r in (.spotify, "listening on spotify", "the songs \(s.artist) fans also play") },
        { s, r in (.spotify, "listening on spotify", "a \(s.genre) record with \(200 + Int(r.next() % 9000)) monthly listeners") },
        { s, r in (.bandcamp, "listening on bandcamp", "a \(s.genre) demo, name your price") },
        { s, r in (.youtube, "listening on youtube", "a live set by \(s.artist)") },
        { s, r in (.reddit, "browsing r/ifyoulikeblank", "\"if you like \(s.artist)\", \(12 + Int(r.next() % 180)) replies") },
        { s, r in (.reddit, "reading r/listentothis", "top of the month in \(s.genre)") },
        { s, r in (.reddit, "reading r/indieheads", "a thread on \(s.album)") },
        { s, r in (.bandcamp, "digging bandcamp", "\(s.genre), newest first") },
        { s, r in (.bandcamp, "digging bandcamp", "labels that put out \(s.artist)") },
        { s, r in (.discogs, "checking discogs", "\(s.artist)'s credits and side projects") },
        { s, r in (.discogs, "checking discogs", "who played on \(s.album)") },
        { s, r in (.wikipedia, "reading wikipedia", "\(s.artist)'s early years") },
        { s, r in (.youtube, "listening on youtube", "a \(1968 + Int(r.next() % 50)) session that sounds like \(s.otherArtist)") },
        { s, r in (.whosampled, "tracing samples", "what \(s.track) is built on") },
        { s, r in (.rym, "reading rateyourmusic", "lists with \(s.album) on them") },
        { s, r in (.genius, "reading genius", "the credits on \(s.track)") },
        { s, r in (nil, "cross-checking", "\(40 + Int(r.next() % 300)) songs against your taste") },
        { s, r in (nil, "following a lead", "from \(s.artist) to \(s.otherArtist)") },
    ]
}

/// A tiny, deterministic random generator (the same step on every device and view).
struct SplitMix {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// A mock of the page Worm is on: the site's accent, its host, and the shape of
/// that kind of page (a score, a waveform, a thread, a tag grid…). Drawn, not
/// captured, so any step has a picture.
struct ResearchThumb: View {
    let source: ResearchSource
    var size = CGSize(width: 74, height: 50)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                Circle().fill(source.accent).frame(width: 5, height: 5)
                Text(source.host)
                    .font(.system(size: 6.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.black.opacity(0.55))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(height: 11)
            .background(Color(white: 0.94))
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .frame(width: size.width, height: size.height)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.black.opacity(0.1), lineWidth: 0.6))
        .accessibilityHidden(true)
    }

    private func lines(_ widths: [CGFloat], color: Color = Color.black.opacity(0.14)) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(widths.enumerated()), id: \.offset) { _, w in
                Capsule().fill(color).frame(width: w, height: 2.5)
            }
        }
    }

    @ViewBuilder private var page: some View {
        switch source {
        case .pitchfork:
            HStack(spacing: 5) {
                Circle().stroke(source.accent, lineWidth: 1.5).frame(width: 22, height: 22)
                    .overlay(Text("8.6").font(.system(size: 7, weight: .black)).foregroundStyle(.black))
                lines([28, 22, 26, 16])
            }
        case .soundcloud, .youtube, .spotify:
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(alignment: .center, spacing: 1.5) {
                    ForEach(0..<16, id: \.self) { i in
                        Capsule()
                            .fill(source == .youtube ? Color.white.opacity(0.85)
                                  : Double(i) < 16 * (t.truncatingRemainder(dividingBy: 6) / 6) ? source.accent
                                  : source == .spotify ? Color.white.opacity(0.3) : Color.black.opacity(0.22))
                            .frame(width: 2, height: 4 + 16 * abs(sin(Double(i) * 1.7 + t * (source == .youtube ? 3 : 1.2))))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(source == .youtube ? Color(white: 0.1) : source == .spotify ? Color(white: 0.09) : Color.white)
                .overlay(alignment: .bottomLeading) {
                    if source == .youtube { Capsule().fill(source.accent).frame(width: 30, height: 2).padding(3) }
                }
            }
        case .reddit:
            VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    HStack(spacing: 3) {
                        Image(systemName: "arrowtriangle.up.fill").font(.system(size: 5)).foregroundStyle(source.accent)
                        Capsule().fill(Color.black.opacity(0.16)).frame(width: [40, 32, 44][i], height: 2.5)
                    }
                }
            }
        case .bandcamp:
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(14), spacing: 3), count: 4), spacing: 3) {
                ForEach(0..<8, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hue: Double(i) * 0.13, saturation: 0.35, brightness: 0.75))
                        .frame(width: 14, height: 14)
                }
            }
        case .discogs, .rym:
            VStack(alignment: .leading, spacing: 3.5) {
                ForEach(0..<4, id: \.self) { i in
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.25)).frame(width: 6, height: 6)
                        Capsule().fill(source == .rym && i == 0 ? source.accent.opacity(0.6) : Color.black.opacity(0.14))
                            .frame(width: [42, 34, 46, 28][i], height: 2.5)
                    }
                }
            }
        case .wikipedia:
            VStack(alignment: .leading, spacing: 3) {
                Capsule().fill(Color.black.opacity(0.5)).frame(width: 34, height: 3.5)
                lines([58, 54, 60, 40])
            }
        case .whosampled:
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2).fill(source.accent.opacity(0.85)).frame(width: 16, height: 16)
                Image(systemName: "arrow.left").font(.system(size: 7, weight: .bold)).foregroundStyle(.black.opacity(0.5))
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.85, green: 0.65, blue: 0.3)).frame(width: 16, height: 16)
            }
        case .genius:
            VStack(alignment: .leading, spacing: 3) {
                Capsule().fill(source.accent).frame(width: 40, height: 5)
                lines([52, 44, 50])
            }
        }
    }
}
