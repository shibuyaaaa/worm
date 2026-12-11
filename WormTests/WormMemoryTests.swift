import XCTest
@testable import Worm

/// Saved tracks, removed finds and notes persist, and become the "memory" slice
/// the server reads.
@MainActor
final class WormMemoryTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "worm.tests.memory"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func song(_ title: String) -> FoundSong { FoundSong(title: title, artist: "Someone", artwork: nil) }

    func testSavingTogglesAndPersists() {
        let memory = WormMemory(defaults: defaults)
        memory.toggleSaved(song("A"))
        memory.toggleSaved(song("B"))
        memory.toggleSaved(song("A"))   // un-save
        let relaunched = WormMemory(defaults: defaults)
        XCTAssertEqual(relaunched.saved.map(\.title), ["B"])
        XCTAssertTrue(relaunched.isSaved(song("B")))
        XCTAssertFalse(relaunched.isSaved(song("A")))
    }

    func testMemorySliceCarriesNotesSavesAndRemovals() throws {
        let memory = WormMemory(defaults: defaults)
        XCTAssertNil(memory.slice, "nothing to remember yet")
        memory.addNote("  less sad piano  ")
        memory.addNote("   ")   // ignored
        memory.toggleSaved(song("Kept"))
        memory.recordRemoved(song("Gone"))
        let slice = try XCTUnwrap(WormMemory(defaults: defaults).slice)
        XCTAssertEqual(slice.node, "memory")
        XCTAssertTrue(slice.summary.contains("- less sad piano"))
        XCTAssertTrue(slice.summary.contains("- Kept — Someone"))
        XCTAssertTrue(slice.summary.contains("- Gone — Someone"))
        XCTAssertEqual(WormMemory(defaults: defaults).notes.count, 1)
    }

    func testSwipedAwayFindLeavesTheList() {
        struct Cached: Codable { let revealDate: String; let recommendations: [FoundSong] }
        defaults.set("2026-12-11", forKey: "worm.digRevealDate")
        defaults.set(try! JSONEncoder().encode(Cached(revealDate: "2026-12-11", recommendations: [song("A"), song("B")])),
                     forKey: "worm.digRecs")
        let cycle = DigCycleCoordinator(defaults: defaults)
        cycle.archiveCurrentBatch()
        cycle.removeFind(song("A"))
        XCTAssertEqual(DigCycleCoordinator(defaults: defaults).finds.flatMap(\.songs).map(\.title), ["B"])
        cycle.removeFind(song("B"))
        XCTAssertTrue(DigCycleCoordinator(defaults: defaults).finds.isEmpty, "an emptied batch goes too")
    }
}
