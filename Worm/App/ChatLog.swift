import Foundation
import Observation
import UIKit

/// The words in the chat with Worm: what they sent (typed, a photo, a Shazam
/// match) and what Worm said back. Finds stay in `DigCycleCoordinator.finds`;
/// the thread weaves the two together. Each entry remembers which batch of
/// finds was last when it was said (`after`), and a reply that brought songs
/// back points at that batch (`batchID`), so the thread can be rebuilt in order
/// from both lists. Kept on the phone; photos are saved beside it.
@MainActor
@Observable
final class ChatLog {
    struct Entry: Codable, Identifiable, Hashable {
        enum Role: String, Codable { case user, worm }

        /// A song Shazam heard, shown on their message.
        struct Heard: Codable, Hashable {
            let title: String
            let artist: String
            let artwork: String?
        }

        let id: UUID
        let role: Role
        var text: String
        let date: Date
        /// The emoji Worm ate for this message (on Worm's reply).
        var emoji: String? = nil
        /// A photo they sent, saved on the phone (file name).
        var photo: String? = nil
        var heard: Heard? = nil
        /// The batch of finds this reply brought back, if any.
        var batchID: String? = nil
        /// On Worm's reply: how he set out to answer, and what he did.
        var approach: String? = nil
        var steps: [String]? = nil
        /// The last batch in the thread when this was said (nil: before any).
        let after: String?
    }

    private static let key = "worm.chat"
    private let defaults: UserDefaults
    private(set) var entries: [Entry] = []
    /// True while Worm is working on their last message (the typing dots).
    private(set) var isReplying = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
    }

    @discardableResult
    func say(_ text: String, photo: UIImage? = nil, heard: Entry.Heard? = nil, after: String?) -> Entry {
        let entry = Entry(id: UUID(), role: .user, text: text, date: .now,
                          photo: photo.flatMap(Self.savePhoto), heard: heard, after: after)
        entries.append(entry)
        isReplying = true
        persist()
        return entry
    }

    func reply(_ text: String, emoji: String?, batchID: String?, after: String?,
               approach: String? = nil, steps: [String]? = nil) {
        entries.append(Entry(id: UUID(), role: .worm, text: text, date: .now, emoji: emoji,
                             batchID: batchID, approach: approach, steps: steps, after: after))
        isReplying = false
        persist()
    }

    /// Entries said after `batch` (nil: before any batch) that didn't bring back
    /// a batch of their own, in order.
    func loose(after batch: String?) -> [Entry] {
        entries.filter { $0.after == batch && $0.batchID == nil && !answered($0) }
    }

    /// The message and the reply that brought back `batch`.
    func exchange(for batch: String) -> [Entry] {
        guard let reply = entries.first(where: { $0.batchID == batch }),
              let i = entries.firstIndex(of: reply) else { return [] }
        let ask = entries[..<i].last { $0.role == .user }
        return [ask, reply].compactMap { $0 }
    }

    /// A message whose reply brought back a batch: it's shown with that batch.
    private func answered(_ entry: Entry) -> Bool {
        guard entry.role == .user, let i = entries.firstIndex(of: entry), i + 1 < entries.count else { return false }
        let next = entries[i + 1]
        return next.role == .worm && next.batchID != nil
    }

    // MARK: Photos

    static func photo(_ name: String) -> UIImage? {
        UIImage(contentsOfFile: directory.appendingPathComponent(name).path)
    }

    private static var directory: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("chat-photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func savePhoto(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.7) else { return nil }
        let name = "\(UUID().uuidString).jpg"
        do { try data.write(to: directory.appendingPathComponent(name), options: .atomic) } catch { return nil }
        return name
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Self.key) }
    }
}

extension ChatLog {
    /// A photo as a JPEG for the server: at most 1024px on the long side.
    static func jpeg(_ image: UIImage, maxSide: CGFloat = 1024) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image.jpegData(compressionQuality: 0.8) }
        let scale = maxSide / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.jpegData(compressionQuality: 0.8)
    }
}
