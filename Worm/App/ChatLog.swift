import Foundation
import Observation
import UIKit

/// The words in Worm's threads: what they sent (typed, a photo, a Shazam match)
/// and what Worm said back. Each ask from the dig opens its own thread, named
/// by Worm, and follow-ups stay in it. The dig threads (the current one, and
/// one per past delivery) are built from the finds in `DigCycleCoordinator`;
/// only ask threads live here. Kept on the phone; photos are saved beside it.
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
        /// The batch of finds this reply brought back (its page), if any.
        var batchID: String? = nil
        /// On Worm's reply: how he set out to answer, and what he did.
        var approach: String? = nil
        var steps: [String]? = nil
        /// Kept for entries from before threads; unused now.
        var after: String? = nil
        /// The thread it belongs to.
        var thread: String? = nil
    }

    /// One conversation that started from an ask.
    struct Thread: Codable, Identifiable, Hashable {
        let id: String
        var title: String
        let created: Date
        var updated: Date
    }

    private static let key = "worm.chat"
    private static let threadsKey = "worm.chat.threads"
    private let defaults: UserDefaults
    private(set) var entries: [Entry] = []
    /// Newest activity first.
    private(set) var threads: [Thread] = []
    /// The thread Worm is working on a reply in (the typing dots), if any.
    private(set) var replyingIn: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
        if let data = defaults.data(forKey: Self.threadsKey),
           let saved = try? JSONDecoder().decode([Thread].self, from: data) {
            threads = saved
        }
        adoptLooseEntries()
    }

    func entries(in thread: String) -> [Entry] { entries.filter { $0.thread == thread } }

    func isReplying(in thread: String) -> Bool { replyingIn == thread }

    /// A new thread for an ask, titled with what they said until Worm names it.
    func startThread(_ firstWords: String) -> String {
        let id = "ask-\(UUID().uuidString)"
        let title = firstWords.isEmpty ? "a photo" : String(firstWords.prefix(60))
        threads.insert(Thread(id: id, title: title, created: .now, updated: .now), at: 0)
        persist()
        return id
    }

    @discardableResult
    func say(_ text: String, photo: UIImage? = nil, heard: Entry.Heard? = nil, in thread: String) -> Entry {
        let entry = Entry(id: UUID(), role: .user, text: text, date: .now,
                          photo: photo.flatMap(Self.savePhoto), heard: heard, thread: thread)
        entries.append(entry)
        replyingIn = thread
        touch(thread)
        persist()
        return entry
    }

    func reply(_ text: String, emoji: String?, batchID: String?, in thread: String,
               approach: String? = nil, steps: [String]? = nil, title: String? = nil) {
        entries.append(Entry(id: UUID(), role: .worm, text: text, date: .now, emoji: emoji,
                             batchID: batchID, approach: approach, steps: steps, thread: thread))
        if replyingIn == thread { replyingIn = nil }
        // Worm names the thread from his first reply ("an album for a sunday morning").
        if let title, !title.isEmpty, let i = threads.firstIndex(where: { $0.id == thread }),
           entries(in: thread).filter({ $0.role == .worm }).count == 1 {
            threads[i].title = title
        }
        touch(thread)
        persist()
    }

    private func touch(_ thread: String) {
        guard let i = threads.firstIndex(where: { $0.id == thread }) else { return }
        threads[i].updated = .now
        threads.sort { $0.updated > $1.updated }
    }

    /// Entries from before threads: each of their messages and Worm's reply to it
    /// becomes a thread of its own.
    private func adoptLooseEntries() {
        guard entries.contains(where: { $0.thread == nil }) else { return }
        var current: String?
        for i in entries.indices where entries[i].thread == nil {
            if entries[i].role == .user || current == nil {
                let id = "ask-\(entries[i].id.uuidString)"
                let title = entries[i].text.isEmpty ? "a photo" : String(entries[i].text.prefix(60))
                threads.append(Thread(id: id, title: title, created: entries[i].date, updated: entries[i].date))
                current = id
            }
            entries[i].thread = current
            if let t = threads.firstIndex(where: { $0.id == current }) { threads[t].updated = entries[i].date }
        }
        threads.sort { $0.updated > $1.updated }
        persist()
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
        if let data = try? JSONEncoder().encode(threads) { defaults.set(data, forKey: Self.threadsKey) }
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
