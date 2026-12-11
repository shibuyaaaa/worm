import XCTest
@testable import Worm

/// Finds never expire: each delivered batch is appended to a permanent list,
/// a song found once is never added again, and the list survives a relaunch.
@MainActor
final class FindsArchiveTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "worm.tests.finds"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func song(_ title: String) -> FoundSong {
        FoundSong(title: title, artist: "Someone", artwork: nil)
    }

    /// Stage a cached batch the way the coordinator persists one.
    private func stageBatch(_ date: String, _ titles: [String]) {
        struct Cached: Codable { let revealDate: String; let recommendations: [FoundSong] }
        defaults.set(date, forKey: "worm.digRevealDate")
        defaults.set(try! JSONEncoder().encode(Cached(revealDate: date, recommendations: titles.map(song))),
                     forKey: "worm.digRecs")
    }

    func testBatchesAccumulateAndPersist() {
        stageBatch("2026-12-10", ["A", "B", "C"])
        XCTAssertEqual(DigCycleCoordinator(defaults: defaults).archiveCurrentBatch()?.songs.count, 3)

        stageBatch("2026-12-11", ["D", "E", "F"])
        let next = DigCycleCoordinator(defaults: defaults)
        XCTAssertNotNil(next.archiveCurrentBatch())

        let relaunched = DigCycleCoordinator(defaults: defaults)
        XCTAssertEqual(relaunched.finds.map(\.date), ["2026-12-10", "2026-12-11"])
        XCTAssertEqual(relaunched.finds.flatMap(\.songs).map(\.title), ["A", "B", "C", "D", "E", "F"])
    }

    func testFirstFindsShowNowAndKeepTheUpcomingBatch() throws {
        stageBatch("2026-12-12", ["Next1", "Next2", "Next3"])   // tomorrow's, cached ahead
        let cycle = DigCycleCoordinator(defaults: defaults)
        let json = #"{"ok":true,"cycleDate":"2026-12-11","recommendations":[{"rank":1,"title":"First","artist":"Someone"}]}"#
        let run = try JSONDecoder().decode(WormAPI.DigRunResponse.self, from: Data(json.utf8))

        XCTAssertEqual(cycle.archiveFirstFinds(run)?.songs.map(\.title), ["First"])
        XCTAssertEqual(cycle.lastRevealedDate, "2026-12-11", "the first slot counts as seen")
        XCTAssertEqual(cycle.revealDate, "2026-12-12", "the upcoming batch is untouched")
        XCTAssertEqual(cycle.recommendations.map(\.title), ["Next1", "Next2", "Next3"])
    }

    func testServerWordsRefreshSavedFinds() {
        stageBatch("2026-12-10", ["A", "B"])
        let cycle = DigCycleCoordinator(defaults: defaults)
        cycle.archiveCurrentBatch()
        let editorial = FoundSongEditorial(journeyID: "j", journeyTitle: "t", routeSummary: "r", scoutQuery: nil,
                                           scoutReason: "s", evidence: [], confidence: nil, assayScore: nil,
                                           facetName: "The Noir Mystic", blurb: "a blurb")
        cycle.refreshFinds(with: [FoundSong(title: "A", artist: "Someone", artwork: nil, editorial: editorial, songsConsidered: 117)])
        let relaunched = DigCycleCoordinator(defaults: defaults)
        let a = relaunched.finds[0].songs[0]
        XCTAssertEqual(a.editorial?.blurb, "a blurb")
        XCTAssertEqual(relaunched.finds[0].songsConsidered, 117)
        XCTAssertNil(relaunched.finds[0].songs[1].editorial, "other finds untouched")
        XCTAssertEqual(relaunched.finds.flatMap(\.songs).count, 2, "nothing added or removed")
    }

    func testSavedOrRemovedSongsNeverComeBack() {
        stageBatch("2026-12-10", ["A", "B", "C"])
        let cycle = DigCycleCoordinator(defaults: defaults)
        cycle.archiveCurrentBatch()
        cycle.removeFind(FoundSong(title: "A", artist: "Someone", artwork: nil))   // saved or swiped
        cycle.forget(["c|someone"])                                                  // saved before tracking
        XCTAssertEqual(cycle.finds.flatMap(\.songs).map(\.title), ["B"])

        stageBatch("2026-12-11", ["A", "C", "D"])   // the same songs sent again
        let next = DigCycleCoordinator(defaults: defaults)
        XCTAssertEqual(next.archiveCurrentBatch()?.songs.map(\.title), ["D"])
    }

    func testFirstFindsOnlyOnce() throws {
        let cycle = DigCycleCoordinator(defaults: defaults)
        XCTAssertFalse(cycle.firstFindsDone)
        let json = #"{"ok":true,"cycleDate":"2026-12-11","recommendations":[{"rank":1,"title":"First","artist":"Someone"}]}"#
        cycle.archiveFirstFinds(try JSONDecoder().decode(WormAPI.DigRunResponse.self, from: Data(json.utf8)))
        cycle.removeFind(FoundSong(title: "First", artist: "Someone", artwork: nil))
        let relaunched = DigCycleCoordinator(defaults: defaults)
        XCTAssertTrue(relaunched.finds.isEmpty)
        XCTAssertTrue(relaunched.firstFindsDone, "an emptied feed counts down instead of digging first finds again")
    }

    func testRedeliveredSongsAreNotAddedTwice() {
        stageBatch("2026-12-10", ["A", "B", "C"])
        let cycle = DigCycleCoordinator(defaults: defaults)
        cycle.archiveCurrentBatch()
        XCTAssertNil(cycle.archiveCurrentBatch(), "the same batch again adds nothing")

        stageBatch("2026-12-11", ["C", "D"])
        let next = DigCycleCoordinator(defaults: defaults)
        XCTAssertEqual(next.archiveCurrentBatch()?.songs.map(\.title), ["D"])
    }
}
