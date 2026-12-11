import Foundation
import Observation

struct FoundSongEditorial: Codable, Hashable {
    let journeyID: String
    let journeyTitle: String
    let routeSummary: String
    let scoutQuery: String?
    let scoutReason: String
    let evidence: [String]
    let confidence: Double?
    let assayScore: Double?
    /// Why this pick is for them, in Worm's voice, written server-side from the
    /// dig trail and their taste identity.
    var because: String? = nil
    /// The side of their aesthetic identity this pick is for ("for ...").
    var forYou: String? = nil
    /// Where the dig started in their music and where it looked ("from ...").
    var lineage: String? = nil
    /// The facet of their taste this pick was dug for ("The Noir Mystic").
    var facetName: String? = nil
    /// How the song fits that facet, grounded in a web search, server-written.
    var blurb: String? = nil
    /// The blurb in one short line, for the pick's bubble.
    var headline: String? = nil
    /// The lead artist's Spotify followers and popularity (0-100), when known.
    var artistFollowers: Int? = nil
    var artistPopularity: Int? = nil
}

/// A resolved recommendation for the daily reveal. Artwork is optional so the UI
/// can show a neutral placeholder rather than a mismatched cover.
struct FoundSong: Codable, Hashable {
    let title: String
    let artist: String
    let artwork: String?
    let spotifyURL: String?
    let previewURL: String?
    let why: String?
    let editorial: FoundSongEditorial?
    /// Distinct songs the dig went through to find this pick's batch.
    var songsConsidered: Int? = nil

    init(
        title: String,
        artist: String,
        artwork: String?,
        spotifyURL: String? = nil,
        previewURL: String? = nil,
        why: String? = nil,
        editorial: FoundSongEditorial? = nil,
        songsConsidered: Int? = nil
    ) {
        self.title = title
        self.artist = artist
        self.artwork = artwork
        self.spotifyURL = spotifyURL
        self.previewURL = previewURL
        self.why = why
        self.editorial = editorial
        self.songsConsidered = songsConsidered
    }
}

/// One delivery's finds, kept forever. `date` is the batch's reveal date
/// (yyyy-MM-dd), which is also its identity.
struct DeliveredBatch: Codable, Hashable, Identifiable {
    let date: String
    var songs: [FoundSong]
    var id: String { date }
    /// Set when this batch answers something they asked for in "+" (its title).
    var request: String? = nil
    /// "playlist", "find" or "facet", for asked-for batches.
    var requestKind: String? = nil
    /// The artist or album an asked-for find came back with; its songs follow.
    var subject: WormAPI.AskSubject? = nil
    /// The side of their taste a facet ask added; this batch is its start.
    var facet: WormAPI.AskFacet? = nil
    /// For an ask's page: how Worm set out to answer it, and what he did.
    var approach: String? = nil
    var steps: [String]? = nil
    /// The Spotify playlist made from it, once made.
    var playlistURL: String? = nil
    /// Distinct songs the dig went through to find this batch, when known.
    var songsConsidered: Int? { songs.compactMap(\.songsConsidered).first }
}

/// The immutable inputs needed to sync one daily dig. Keeping these separate
/// from the Home view makes the network boundary explicit and testable.
struct DigCycleSyncInput {
    let deliveryHour: Int
    let deliveryMinute: Int
    let wormName: String?
    let nodes: WormAPI.WormNodesPayload
    let textSlices: [WormAPI.TextSlice]
    let spotifyRefreshToken: String?
}

/// Owns the daily recommendation cycle: persisted batch state, deadline
/// resolution, backend synchronization, and reset. `WormHomeView` owns only the
/// presentation state (setup, waiting, and arrived).
@MainActor
@Observable
final class DigCycleCoordinator {
    private struct CachedRecommendations: Codable {
        let revealDate: String
        let recommendations: [FoundSong]
    }

    private enum Key {
        static let recommendations = "worm.digRecs"
        static let revealDate = "worm.digRevealDate"
        static let lastRevealedDate = "worm.lastRevealedDate"
        static let finds = "worm.finds"
        static let gone = "worm.finds.gone"
        static let firstFindsDone = "worm.finds.firstDone"
    }

    private let defaults: UserDefaults
    private(set) var recommendations: [FoundSong] = []
    private(set) var deadline: Date?
    private(set) var isSyncing = false
    private(set) var isDiggingFirstFinds = false
    private(set) var revealDate: String
    private(set) var lastRevealedDate: String
    /// Everything Worm has ever delivered, oldest first. Finds never expire: this
    /// is only ever appended to, and nothing in the app clears it.
    private(set) var finds: [DeliveredBatch] = []
    /// Songs that have left the feed (saved or swiped away): never added again.
    private(set) var goneKeys: Set<String> = []
    /// The right-away first finds happen once; after that an empty feed just
    /// counts down to the next delivery.
    private(set) var firstFindsDone = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.revealDate = defaults.string(forKey: Key.revealDate) ?? ""
        self.lastRevealedDate = defaults.string(forKey: Key.lastRevealedDate) ?? ""
        loadCachedRecommendations()
        if let data = defaults.data(forKey: Key.finds),
           let saved = try? JSONDecoder().decode([DeliveredBatch].self, from: data) {
            finds = saved
        }
        goneKeys = Set(defaults.stringArray(forKey: Key.gone) ?? [])
        // Anyone who has already had finds or a delivery is past their first finds.
        // Write the flag only when it changes: this runs every time Home is built,
        // and any UserDefaults write re-renders @AppStorage views (RootView), which
        // builds Home again, an endless render loop.
        let stored = defaults.bool(forKey: Key.firstFindsDone)
        firstFindsDone = stored || !finds.isEmpty || !lastRevealedDate.isEmpty
        if firstFindsDone, !stored { defaults.set(true, forKey: Key.firstFindsDone) }
    }

    static func key(_ song: FoundSong) -> String { "\(song.title)|\(song.artist)".lowercased() }

    /// Songs that left the feed some other way (saved or removed before this
    /// was tracked): drop them from the feed and never add them again.
    /// How many songs a day they chose in onboarding, 1 to 5 (default 3). Sent
    /// with every profile upload; the server digs that many.
    nonisolated static let songsPerDayKey = "worm.songsPerDay"
    nonisolated static var songsPerDay: Int {
        let n = UserDefaults.standard.integer(forKey: songsPerDayKey)
        return (1...5).contains(n) ? n : 3
    }
    /// Picks that make a delivery ready: all of them up to three (the server's rule).
    nonisolated static var readyCount: Int { min(3, songsPerDay) }

    func forget(_ keys: Set<String>) {
        let fresh = keys.subtracting(goneKeys)
        guard !fresh.isEmpty else { return }
        goneKeys.formUnion(fresh)
        defaults.set(Array(goneKeys), forKey: Key.gone)
        let before = finds.flatMap(\.songs).count
        finds = finds.compactMap { batch in
            var batch = batch
            batch.songs = batch.songs.filter { !goneKeys.contains(Self.key($0)) }
            return batch.songs.isEmpty ? nil : batch
        }
        if finds.flatMap(\.songs).count != before { persistFinds() }
    }

    /// Finds are copies kept on the phone, so when the server sends picks the
    /// person already has, take its newer words for them (blurb, facet, the
    /// song count). Nothing is added or removed here.
    func refreshFinds(with fresh: [FoundSong]) {
        guard !fresh.isEmpty, !finds.isEmpty else { return }
        let key = { (s: FoundSong) in "\(s.title)|\(s.artist)".lowercased() }
        let byKey = Dictionary(fresh.map { (key($0), $0) }, uniquingKeysWith: { a, _ in a })
        var changed = false
        finds = finds.map { batch in
            var batch = batch
            batch.songs = batch.songs.map { old in
                guard let new = byKey[key(old)],
                      new.editorial != old.editorial || new.why != old.why || new.songsConsidered != old.songsConsidered
                else { return old }
                changed = true
                return FoundSong(title: old.title, artist: old.artist, artwork: new.artwork ?? old.artwork,
                                 spotifyURL: new.spotifyURL ?? old.spotifyURL, previewURL: new.previewURL ?? old.previewURL,
                                 why: new.why ?? old.why, editorial: new.editorial ?? old.editorial,
                                 songsConsidered: new.songsConsidered ?? old.songsConsidered)
            }
            return batch
        }
        if changed, let data = try? JSONEncoder().encode(finds) {
            defaults.set(data, forKey: Key.finds)
        }
    }

    /// The one way a find leaves the list: the person swiped it away. Finds never
    /// expire on their own. A batch with nothing left in it goes too.
    func removeFind(_ song: FoundSong) {
        let key = { (s: FoundSong) in "\(s.title)|\(s.artist)".lowercased() }
        finds = finds.compactMap { batch in
            var batch = batch
            batch.songs = batch.songs.filter { key($0) != key(song) }
            return batch.songs.isEmpty ? nil : batch
        }
        goneKeys.insert(Self.key(song))
        defaults.set(Array(goneKeys), forKey: Key.gone)
        persistFinds()
    }

    /// Tracks found for something they asked for in "+", added to the bottom of
    /// their finds under the ask. Returns the new batch's id.
    @discardableResult
    func addRequestBatch(title: String, kind: String, subject: WormAPI.AskSubject? = nil,
                         facet: WormAPI.AskFacet? = nil, approach: String? = nil, steps: [String]? = nil,
                         songs all: [FoundSong]) -> String? {
        let songs = all.filter { !goneKeys.contains(Self.key($0)) }
        guard !songs.isEmpty else { return nil }
        let id = "request-\(UUID().uuidString)"
        finds.append(DeliveredBatch(date: id, songs: songs, request: title, requestKind: kind, subject: subject, facet: facet,
                                     approach: approach, steps: steps))
        persistFinds()
        return id
    }

    func setPlaylistURL(_ url: URL, forBatch id: String) {
        guard let i = finds.firstIndex(where: { $0.id == id }) else { return }
        finds[i].playlistURL = url.absoluteString
        persistFinds()
    }

    private func persistFinds() {
        if let data = try? JSONEncoder().encode(finds) {
            defaults.set(data, forKey: Key.finds)
        }
    }

    /// Move the due batch into the permanent finds. Songs already found on an
    /// earlier day are skipped, so a re-delivered batch never doubles up.
    /// Returns the new batch, or nil when there was nothing new to add.
    @discardableResult
    func archiveCurrentBatch() -> DeliveredBatch? {
        guard !revealDate.isEmpty, !recommendations.isEmpty else { return nil }
        let key = { (song: FoundSong) in "\(song.title)|\(song.artist)".lowercased() }
        let known = Set(finds.flatMap(\.songs).map(key)).union(goneKeys)
        let fresh = recommendations.filter { !known.contains(key($0)) }
        guard !fresh.isEmpty else { return nil }
        var date = revealDate
        while finds.contains(where: { $0.date == date }) { date += "+" }   // two batches on one day
        let batch = DeliveredBatch(date: date, songs: fresh)
        finds.append(batch)
        if let data = try? JSONEncoder().encode(finds) {
            defaults.set(data, forKey: Key.finds)
        }
        return batch
    }

    /// A cached batch becomes reviewable only at its scheduled delivery moment.
    /// We intentionally cache tomorrow's dig ahead of time, so cache presence
    /// alone must never bypass today's digging screen.
    func hasReadyReveal(
        deliveryHour: Int,
        deliveryMinute: Int,
        testDeadline: TimeInterval = 0,
        now: Date = .now
    ) -> Bool {
        guard !revealDate.isEmpty, recommendations.count >= Self.readyCount else { return false }
        if testDeadline > 0 {
            return Date(timeIntervalSinceReferenceDate: testDeadline) <= now
        }
        guard let moment = revealMoment(revealDate, hour: deliveryHour, minute: deliveryMinute) else { return false }
        return moment <= now
    }

    func beginWaiting(input: DigCycleSyncInput, testDeadline: TimeInterval, now: Date = .now) {
        loadCachedRecommendations()
        deadline = resolvedDeadline(input: input, testDeadline: testDeadline, now: now)
    }

    func remaining(at now: Date = .now) -> TimeInterval {
        max(0, (deadline ?? .distantPast).timeIntervalSince(now))
    }

    func formattedRemaining(at now: Date = .now) -> String {
        let total = Int(remaining(at: now).rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours)h \(minutes)m \(seconds)s" }
        if minutes > 0 { return "\(minutes)m \(seconds)s" }
        return "\(seconds)s"
    }

    /// Returns true when a newly received batch is already due and Home should
    /// transition directly to its arrived/reveal state.
    func sync(input: DigCycleSyncInput, testDeadline: TimeInterval, now: Date = .now) async -> Bool {
        guard !isSyncing else { return false }
        isSyncing = true
        defer { isSyncing = false }

        await WormAPI.putProfile(deliveryHour: input.deliveryHour, deliveryMinute: input.deliveryMinute, wormName: input.wormName, nodes: input.nodes, textSlices: input.textSlices)
        if let token = input.spotifyRefreshToken { await WormAPI.postSpotifySource(refreshToken: token) }

        var response = await WormAPI.fetchToday()
        if let response { refreshFinds(with: mapped(response.recommendations, considered: response.songsConsidered)) }
        let alreadyAcknowledged = response?.cycleDate.map { String($0.prefix(10)) } == lastRevealedDate
        if response == nil || response?.ready != true || alreadyAcknowledged,
           let run = await WormAPI.triggerDig(), let recommendations = run.recommendations, !recommendations.isEmpty {
            response = WormAPI.TodayResponse(ready: true, cycleDate: run.cycleDate, deliveryHour: input.deliveryHour, deliveryMinute: input.deliveryMinute, recommendations: recommendations, songsConsidered: run.songsConsidered)
        }
        return apply(response, input: input, testDeadline: testDeadline, now: now)
    }

    /// The first payoff: with no finds yet, dig the most recent delivery slot
    /// (already passed, so due now) rather than waiting for the next one. Uploads
    /// the profile first, since the server digs from it.
    func digFirstFinds(input: DigCycleSyncInput) async -> WormAPI.DigRunResponse? {
        guard finds.isEmpty, !firstFindsDone, !isDiggingFirstFinds else { return nil }
        isDiggingFirstFinds = true
        defer { isDiggingFirstFinds = false }
        await WormAPI.putProfile(deliveryHour: input.deliveryHour, deliveryMinute: input.deliveryMinute, wormName: input.wormName, nodes: input.nodes, textSlices: input.textSlices)
        if let token = input.spotifyRefreshToken { await WormAPI.postSpotifySource(refreshToken: token) }
        if let run = await WormAPI.triggerDig(slot: "latest"), !(run.recommendations ?? []).isEmpty {
            return run
        }
        // A first dig (facets, the dig, blurbs) can outlast the request; the
        // server finishes it anyway and keeps the finds. Watch for them rather
        // than leaving the screen empty until they come back to it.
        let giveUp = Date().addingTimeInterval(5 * 60)
        while Date() < giveUp, !Task.isCancelled, finds.isEmpty {
            try? await Task.sleep(for: .seconds(10))
            if let today = await WormAPI.fetchToday(), today.ready, !today.recommendations.isEmpty {
                return WormAPI.DigRunResponse(ok: true, cycleDate: today.cycleDate,
                                              recommendations: today.recommendations,
                                              songsConsidered: today.songsConsidered)
            }
        }
        return nil
    }

    /// Add the first finds to the permanent list and mark their slot seen, so the
    /// next sync goes on to the upcoming delivery. Any batch already cached for
    /// that upcoming delivery is left as it was.
    @discardableResult
    func archiveFirstFinds(_ run: WormAPI.DigRunResponse) -> DeliveredBatch? {
        guard let cycleDate = run.cycleDate, let picks = run.recommendations, !picks.isEmpty else { return nil }
        let held = (recommendations, revealDate)
        recommendations = mapped(picks, considered: run.songsConsidered)
        revealDate = String(cycleDate.prefix(10))
        refreshFinds(with: recommendations)
        let batch = archiveCurrentBatch()
        markRevealed()
        (recommendations, revealDate) = held
        firstFindsDone = true
        defaults.set(true, forKey: Key.firstFindsDone)
        return batch
    }

    func forceReveal(input: DigCycleSyncInput) async {
        recommendations = []
        revealDate = ""
        defaults.removeObject(forKey: Key.recommendations)

        var response = await WormAPI.fetchToday()
        if response == nil || response?.ready != true,
           let run = await WormAPI.triggerDig(), let recommendations = run.recommendations, !recommendations.isEmpty {
            response = WormAPI.TodayResponse(ready: true, cycleDate: run.cycleDate, deliveryHour: input.deliveryHour, deliveryMinute: input.deliveryMinute, recommendations: recommendations, songsConsidered: run.songsConsidered)
        }
        guard let response, let cycleDate = response.cycleDate, !response.recommendations.isEmpty else { return }
        recommendations = mapped(response.recommendations, considered: response.songsConsidered)
        revealDate = String(cycleDate.prefix(10))
        persist()
    }

    func markRevealed() {
        guard !revealDate.isEmpty else { return }
        lastRevealedDate = revealDate
        defaults.set(lastRevealedDate, forKey: Key.lastRevealedDate)
    }

    func reset(input: DigCycleSyncInput, testDeadline: TimeInterval, now: Date = .now) {
        recommendations = []
        revealDate = ""
        defaults.removeObject(forKey: Key.recommendations)
        defaults.removeObject(forKey: Key.revealDate)
        deadline = resolvedDeadline(input: input, testDeadline: testDeadline, now: now)
    }

    private func apply(_ response: WormAPI.TodayResponse?, input: DigCycleSyncInput, testDeadline: TimeInterval, now: Date) -> Bool {
        guard let response, response.ready, let cycleDate = response.cycleDate, !response.recommendations.isEmpty else { return false }
        let incomingDate = String(cycleDate.prefix(10))
        if incomingDate == lastRevealedDate {
            if testDeadline == 0 { deadline = nextDelivery(input: input, after: now) }
            return false
        }
        recommendations = mapped(response.recommendations, considered: response.songsConsidered)
        revealDate = incomingDate
        persist()
        deadline = resolvedDeadline(input: input, testDeadline: testDeadline, now: now)
        return testDeadline == 0 && (deadline ?? .distantFuture) <= now
    }

    private func loadCachedRecommendations() {
        guard let data = defaults.data(forKey: Key.recommendations),
              let cached = try? JSONDecoder().decode(CachedRecommendations.self, from: data),
              cached.revealDate == revealDate else { return }
        recommendations = cached.recommendations
    }

    private func persist() {
        defaults.set(revealDate, forKey: Key.revealDate)
        if let data = try? JSONEncoder().encode(CachedRecommendations(revealDate: revealDate, recommendations: recommendations)) {
            defaults.set(data, forKey: Key.recommendations)
        }
    }

    private func mapped(_ recommendations: [WormAPI.TodayRec], considered: Int? = nil) -> [FoundSong] {
        recommendations.sorted { $0.rank < $1.rank }.prefix(3).map {
            FoundSong(
                title: $0.title,
                artist: $0.artist,
                artwork: $0.artworkUrl,
                spotifyURL: $0.spotifyUrl,
                previewURL: $0.previewUrl,
                why: $0.why,
                editorial: $0.editorial.map {
                    FoundSongEditorial(
                        journeyID: $0.journeyId,
                        journeyTitle: $0.journeyTitle,
                        routeSummary: $0.routeSummary,
                        scoutQuery: $0.scoutQuery,
                        scoutReason: $0.scoutReason,
                        evidence: $0.evidence,
                        confidence: $0.confidence,
                        assayScore: $0.assayScore,
                        because: $0.because,
                        forYou: $0.forYou,
                        lineage: $0.lineage,
                        facetName: $0.facetName,
                        blurb: $0.blurb,
                        headline: $0.headline,
                        artistFollowers: $0.artistFollowers,
                        artistPopularity: $0.artistPopularity
                    )
                },
                songsConsidered: considered
            )
        }
    }

    private func resolvedDeadline(input: DigCycleSyncInput, testDeadline: TimeInterval, now: Date) -> Date {
        if testDeadline > 0 { return Date(timeIntervalSinceReferenceDate: testDeadline) }
        if !revealDate.isEmpty, revealDate != lastRevealedDate, let date = revealMoment(revealDate, input: input) { return date }
        return nextDelivery(input: input, after: now)
    }

    private func revealMoment(_ date: String, input: DigCycleSyncInput) -> Date? {
        revealMoment(date, hour: input.deliveryHour, minute: input.deliveryMinute)
    }

    private func revealMoment(_ date: String, hour: Int, minute: Int) -> Date? {
        let parts = date.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]; components.month = parts[1]; components.day = parts[2]
        components.hour = hour; components.minute = minute
        return Calendar.current.date(from: components)
    }

    private func nextDelivery(input: DigCycleSyncInput, after date: Date) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        components.hour = input.deliveryHour; components.minute = input.deliveryMinute
        let today = Calendar.current.date(from: components) ?? date
        return today > date ? today : (Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today)
    }
}
