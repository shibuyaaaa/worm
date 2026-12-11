import Foundation

/// Thin client for the Worm dig backend (shibuya-api `/worm`). The app uploads its
/// delivery time + taste profile (and the Spotify refresh token so the server can
/// re-sync headless), triggers/reads the dig, and shows server-computed picks.
///
/// Base URL comes from Info.plist `WormBackendBaseURL` (defaults to the production
/// api.shibuyaaa.com). Identity is a persisted install id (`deviceId`).
enum WormAPI {
    // MARK: Config

    static var baseURL: URL {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "WormBackendBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let raw, !raw.isEmpty, let url = URL(string: raw) { return url }
        return URL(string: "https://api.shibuyaaa.com")!
    }

    static var deviceID: String {
        let key = "worm.deviceId"
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty { return existing }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 120   // the dig can take a while server-side
        c.timeoutIntervalForResource = 180
        return URLSession(configuration: c)
    }()

    // MARK: Models

    struct TextSlice: Codable { let node: String; let summary: String }

    // Structured per-node facts the server dig extracts seeds from — the same
    // fields the on-device `BrainSeedExtractor` reads. Mirrors the backend
    // `dig/context.ts` `WormNodes`. Sensitive nodes stay device-reduced to these
    // small fact arrays; raw media never leaves the device.
    struct ArtistLite: Codable { let name: String; let genres: [String]? }
    struct AlbumLite: Codable { let name: String; let releaseDate: String? }
    struct TrackLite: Codable { let name: String; let artist: String?; let popularity: Int?; let album: AlbumLite? }
    struct SavedAlbumInner: Codable { let name: String; let label: String? }
    struct SavedAlbumLite: Codable { let album: SavedAlbumInner }
    struct SpotifyNodePayload: Codable {
        let topArtistsShort: [ArtistLite]
        let topArtistsMedium: [ArtistLite]
        let topArtistsLong: [ArtistLite]
        let topTracksShort: [TrackLite]
        let topTracksLong: [TrackLite]
        let savedAlbums: [SavedAlbumLite]
        let savedTrackCount: Int
        let playlists: [String]
        let lastSyncedAt: String?
    }
    struct MostPlayedLite: Codable { let artist: String; let playCount: Int }
    struct AppleMusicNodePayload: Codable {
        let genreNames: [String]
        let mostPlayed: [MostPlayedLite]
        let playlists: [String]
        let artistNames: [String]
        let lastSyncedAt: String?
    }
    struct YouTubeNodePayload: Codable {
        let creatorNames: [String]
        let topicCategories: [String]
        let lastSyncedAt: String?
    }
    struct PhotosNodePayload: Codable {
        let locationNames: [String]
        let albumTitles: [String]
        let lastSyncedAt: String?
    }
    struct RecurringEventLite: Codable { let title: String; let hour: Int; let isAllDay: Bool }
    struct CalendarNodePayload: Codable {
        let recurringEvents: [RecurringEventLite]
        let lastSyncedAt: String?
    }
    struct ContactsNodePayload: Codable {
        let cities: [String]
        let lastSyncedAt: String?
    }
    struct SelfieNodePayload: Codable {
        let aesthetics: [String]
        let confidence: Double
        let lastAnalyzedAt: String?
    }
    struct WormNodesPayload: Codable {
        var spotify: SpotifyNodePayload?
        var appleMusic: AppleMusicNodePayload?
        var youtube: YouTubeNodePayload?
        var photos: PhotosNodePayload?
        var calendar: CalendarNodePayload?
        var contacts: ContactsNodePayload?
        var selfie: SelfieNodePayload?

        var isEmpty: Bool {
            spotify == nil && appleMusic == nil && youtube == nil
                && photos == nil && calendar == nil && contacts == nil && selfie == nil
        }
    }

    struct TodayRec: Codable {
        let rank: Int
        let title: String
        let artist: String
        let album: String?
        let spotifyId: String?
        let spotifyUrl: String?
        let previewUrl: String?
        let artworkUrl: String?
        let why: String?
        let editorial: TodayEditorial?
    }
    struct TodayEditorial: Codable {
        let journeyId: String
        let journeyTitle: String
        let routeSummary: String
        let scoutQuery: String?
        let scoutReason: String
        let evidence: [String]
        let confidence: Double?
        let assayScore: Double?
        let because: String?
        let forYou: String?
        let lineage: String?
        let facetName: String?
        let blurb: String?
        var headline: String? = nil
        var artistFollowers: Int? = nil
        var artistPopularity: Int? = nil
    }
    struct TodayResponse: Codable {
        let ready: Bool
        let cycleDate: String?         // reveal date (YYYY-MM-DD) of the upcoming batch
        let deliveryHour: Int?
        let deliveryMinute: Int?
        let recommendations: [TodayRec]
        /// Distinct songs the dig went through to find this batch.
        var songsConsidered: Int? = nil
    }
    struct DigRunResponse: Codable {
        let ok: Bool?
        let cycleDate: String?
        let recommendations: [TodayRec]?
        var songsConsidered: Int? = nil
    }
    struct Insight: Codable {
        let id: Int
        let line: String
        let evidence: String?
        let cycleDate: String?
    }
    private struct InsightsResponse: Codable { let insights: [Insight] }

    // MARK: Calls

    /// Upload delivery time, timezone, name, the structured per-node facts, and
    /// the prose taste slices. `nodes` are what the server dig extracts seeds from
    /// (the whole profile, not just Spotify); `textSlices` feed the taste brief.
    static func putProfile(
        deliveryHour: Int,
        deliveryMinute: Int,
        wormName: String?,
        nodes: WormNodesPayload?,
        textSlices: [TextSlice]
    ) async {
        var body: [String: Any] = [
            "deviceId": deviceID,
            "deliveryHour": deliveryHour,
            "deliveryMinute": deliveryMinute,
            "timezone": TimeZone.current.identifier,
        ]
        if let wormName, !wormName.isEmpty { body["wormName"] = wormName }
        body["songsPerDay"] = DigCycleCoordinator.songsPerDay
        if let nodes, !nodes.isEmpty,
           let data = try? JSONEncoder().encode(nodes),
           let obj = try? JSONSerialization.jsonObject(with: data) {
            body["nodes"] = obj
        }
        if !textSlices.isEmpty {
            body["slices"] = textSlices.map { ["node": $0.node, "summary": $0.summary] }
        }
        _ = await send(path: "/worm/profile", method: "PUT", json: body)
    }

    /// Hand the backend a Spotify refresh token so it can re-sync the node headless.
    static func postSpotifySource(refreshToken: String) async {
        _ = await send(path: "/worm/sources", method: "POST", json: [
            "deviceId": deviceID, "provider": "spotify", "refreshToken": refreshToken,
        ])
    }

    /// Fill the upcoming reveal slot now (setup/manual); returns the run's cycle
    /// date + picks so the caller knows when to reveal them. `slot: "latest"`
    /// fills the most recent delivery that already passed instead: a new user's
    /// first finds, shown right away without using up the upcoming slot.
    static func triggerDig(slot: String? = nil) async -> DigRunResponse? {
        var body: [String: Any] = ["deviceId": deviceID]
        if let slot { body["slot"] = slot }
        guard let data = await send(path: "/worm/dig/run", method: "POST", json: body) else { return nil }
        return try? JSONDecoder().decode(DigRunResponse.self, from: data)
    }

    /// The latest cycle's picks (what the reveal shows).
    static func fetchToday() async -> TodayResponse? {
        guard let data = await send(path: "/worm/today?deviceId=\(deviceID)", method: "GET", json: nil) else { return nil }
        return try? JSONDecoder().decode(TodayResponse.self, from: data)
    }

    /// The insight backlog, newest first.
    static func fetchInsights(limit: Int = 50) async -> [Insight] {
        guard let data = await send(path: "/worm/insights?deviceId=\(deviceID)&limit=\(limit)", method: "GET", json: nil) else { return [] }
        return (try? JSONDecoder().decode(InsightsResponse.self, from: data))?.insights ?? []
    }

    // MARK: Progress

    /// How many songs Worm has gone through for them: the dig in progress and the
    /// total across every dig.
    struct Progress: Codable {
        let digging: Bool
        let tracksSeenNow: Int?
        let totalTracksSeen: Int
    }

    static func fetchProgress() async -> Progress? {
        guard let data = await send(path: "/worm/progress?deviceId=\(deviceID)", method: "GET", json: nil) else { return nil }
        return try? JSONDecoder().decode(Progress.self, from: data)
    }

    // MARK: Ask ("+")

    /// What they typed into "+", read by the server: a playlist request, a find
    /// (tracks, one track, an artist or an album; all real catalog items), or a
    /// note. A find for an artist or album comes back as its `subject` plus a few
    /// of its songs as the way in.
    struct AskTrack: Codable {
        let title: String
        let artist: String
        let album: String?
        let spotifyId: String
        let spotifyUrl: String?
        let previewUrl: String?
        let artworkUrl: String?
        let why: String
    }
    struct AskSubject: Codable, Hashable {
        let type: String        // "artist" | "album"
        let name: String
        let artist: String?
        let year: String?
        let imageUrl: String?
        let spotifyUrl: String?
        let why: String
    }
    /// The side of their taste a facet ask added ("i want to get into disco funk").
    struct AskFacet: Codable, Hashable { let name: String; let summary: String }
    struct AskResponse: Codable {
        let kind: String        // "playlist" | "find" | "facet" | "note"
        /// One emoji for what they said, for the worm to eat.
        var emoji: String? = nil
        /// How Worm set out to answer, and the steps he took.
        var approach: String? = nil
        var steps: [String]? = nil
        let target: String?     // for a find: "tracks" | "track" | "artist" | "album"
        let subject: AskSubject?
        let facet: AskFacet?
        let title: String
        let reply: String
        let tracks: [AskTrack]
    }

    /// `photo`: a JPEG from the chat's camera, with the words or instead of them.
    /// One earlier turn in the thread, so a follow-up can build on it.
    struct AskTurn { let role: String; let text: String; let picks: [String] }

    static func ask(_ text: String, photo: Data? = nil, history: [AskTurn] = []) async -> AskResponse? {
        var body: [String: Any] = ["deviceId": deviceID, "text": text]
        if let photo { body["image"] = photo.base64EncodedString() }
        if !history.isEmpty {
            body["history"] = history.suffix(8).map { ["role": $0.role, "text": $0.text, "picks": $0.picks] }
        }
        guard let data = await send(path: "/worm/ask", method: "POST", json: body) else { return nil }
        return try? JSONDecoder().decode(AskResponse.self, from: data)
    }

    // MARK: Glance

    /// Worm's first impression of a fresh Spotify connect: their musical aesthetic
    /// in a line, the sides of their taste it can already see (each a facet, named,
    /// with a few of their own artists as proof), then what they'd walk out of.
    /// Written server-side from the top lists alone; nil on any failure so the
    /// caller can fall back.
    struct Glance: Decodable {
        struct Side: Decodable, Hashable { let name: String; let line: String; let artists: [String] }
        let aesthetic: String
        /// Their aesthetic in three words ("hushed", "nocturnal", "unhurried").
        let words: [String]
        let sides: [Side]
        let walkOut: String?

        enum CodingKeys: String, CodingKey { case aesthetic, words, sides, walkOut }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            aesthetic = try c.decode(String.self, forKey: .aesthetic)
            words = (try? c.decodeIfPresent([String].self, forKey: .words)) ?? []
            sides = (try? c.decodeIfPresent([Side].self, forKey: .sides)) ?? []
            walkOut = try c.decodeIfPresent(String.self, forKey: .walkOut)
        }

        /// What Worm told them, as the "glance" profile slice: picks are explained
        /// against it, and the server's facets keep the side names it used.
        var summary: String {
            var out = "their aesthetic: \(aesthetic)"
            if !words.isEmpty { out += " (\(words.joined(separator: ", ")))" }
            if !sides.isEmpty {
                out += "\nthe sides of their taste worm named: "
                    + sides.map { "\($0.name) (\($0.line); \($0.artists.joined(separator: ", ")))" }.joined(separator: "; ")
            }
            if let walkOut { out += "\nwhat they'd walk out of: \(walkOut)" }
            return out
        }
    }

    static func glance(_ lists: SpotifyMusicNode.GlanceLists) async -> Glance? {
        let artist = { (a: SpotifyArtist) -> [String: Any] in ["name": a.name, "genres": Array((a.genres ?? []).prefix(3))] }
        let track = { (t: SpotifyTrack) -> [String: Any] in ["name": t.name, "artist": t.artists.first?.name ?? ""] }
        let body: [String: Any] = [
            "deviceId": deviceID,
            "artistsRecent": lists.artistsRecent.prefix(25).map(artist),
            "artistsAlways": lists.artistsAlways.prefix(25).map(artist),
            "tracksRecent": lists.tracksRecent.prefix(25).map(track),
            "tracksAlways": lists.tracksAlways.prefix(25).map(track),
        ]
        guard let data = await send(path: "/worm/glance", method: "POST", json: body) else { return nil }
        return try? JSONDecoder().decode(Glance.self, from: data)
    }

    /// Worm's read of the onboarding selfie, written server-side so the app ships
    /// no model key. The image is read once and never stored. nil on any failure.
    static func selfieRead(jpeg: Data) async -> SelfieAnalysis? {
        let body: [String: Any] = ["deviceId": deviceID, "image": jpeg.base64EncodedString()]
        guard let data = await send(path: "/worm/selfie", method: "POST", json: body) else { return nil }
        return try? JSONDecoder().decode(SelfieAnalysis.self, from: data)
    }

    // MARK: Transport

    private static func send(path: String, method: String, json: [String: Any]?) async -> Data? {
        guard let url = URL(string: path, relativeTo: baseURL) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: json)
        }
        do {
            let (data, response) = try await session.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                print("[WormAPI] \(method) \(path) -> \(http.statusCode)")
                return nil
            }
            return data
        } catch {
            print("[WormAPI] \(method) \(path) failed: \(error.localizedDescription)")
            return nil
        }
    }
}
