import Foundation
import Observation

/// What the person has told Worm directly, and what they've kept or thrown out:
/// notes on what to do better, the tracks they saved, and the finds they
/// removed. Kept on the phone and sent to the server with every profile upload
/// as the "memory" slice, which the dig reads into its taste brief, so notes and
/// saves steer future digs.
@MainActor
@Observable
final class WormMemory {
    struct Note: Codable, Identifiable, Hashable {
        let id: UUID
        let text: String
        let date: Date
    }

    private enum Key {
        static let notes = "worm.memory.notes"
        static let saved = "worm.memory.saved"
        static let removed = "worm.memory.removed"
    }

    private let defaults: UserDefaults
    /// Newest first.
    private(set) var notes: [Note] = []
    /// Saved tracks, most recently saved first.
    private(set) var saved: [FoundSong] = []
    /// "title — artist" of finds they swiped away, most recent first.
    private(set) var removed: [String] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        notes = load([Note].self, Key.notes) ?? []
        saved = load([FoundSong].self, Key.saved) ?? []
        removed = load([String].self, Key.removed) ?? []
    }

    // MARK: Notes

    func addNote(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        notes.insert(Note(id: UUID(), text: text, date: .now), at: 0)
        store(notes, Key.notes)
    }

    func deleteNote(_ note: Note) {
        notes.removeAll { $0.id == note.id }
        store(notes, Key.notes)
    }

    // MARK: Saved tracks

    static func key(_ song: FoundSong) -> String { "\(song.title)|\(song.artist)".lowercased() }

    func isSaved(_ song: FoundSong) -> Bool {
        saved.contains { Self.key($0) == Self.key(song) }
    }

    func toggleSaved(_ song: FoundSong) {
        if isSaved(song) {
            saved.removeAll { Self.key($0) == Self.key(song) }
        } else {
            saved.insert(song, at: 0)
        }
        store(saved, Key.saved)
    }

    func unsave(_ song: FoundSong) {
        saved.removeAll { Self.key($0) == Self.key(song) }
        store(saved, Key.saved)
    }

    // MARK: Removed finds

    func recordRemoved(_ song: FoundSong) {
        let line = "\(song.title) — \(song.artist)"
        removed.removeAll { $0 == line }
        removed.insert(line, at: 0)
        removed = Array(removed.prefix(60))
        store(removed, Key.removed)
    }

    /// Every song that has left the feed: saved or removed.
    var goneKeys: Set<String> {
        var keys = Set(saved.map(Self.key))
        for line in removed {
            let parts = line.components(separatedBy: " — ")
            if parts.count == 2 { keys.insert("\(parts[0])|\(parts[1])".lowercased()) }
        }
        return keys
    }

    // MARK: For the server

    /// The "memory" profile slice, or nil when there's nothing to remember yet.
    var slice: WormAPI.TextSlice? {
        var parts: [String] = []
        if !notes.isEmpty {
            parts.append("Notes they've left for Worm on what to do better (follow these):\n"
                + notes.prefix(30).map { "- \($0.text)" }.joined(separator: "\n"))
        }
        if !saved.isEmpty {
            parts.append("Finds they saved as favourites (more like what makes these right):\n"
                + saved.prefix(40).map { "- \($0.title) — \($0.artist)" }.joined(separator: "\n"))
        }
        if !removed.isEmpty {
            parts.append("Finds they removed (these missed; don't bring back anything like them without a reason):\n"
                + removed.prefix(40).map { "- \($0)" }.joined(separator: "\n"))
        }
        return parts.isEmpty ? nil : WormAPI.TextSlice(node: "memory", summary: parts.joined(separator: "\n\n"))
    }

    // MARK: Storage

    private func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func store<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
