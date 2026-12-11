import SwiftUI

// What Worm does with an ask in the chat: he says he's on it, how he'll answer
// it, and the steps he took, the way an assistant shows its working, then hands
// over a page made for the ask instead of dropping songs into the thread.

/// The pace his steps appear at, for a reply that just arrived.
private let stepPace = 0.6
/// Replies older than this show everything at once.
private let revealWindow: TimeInterval = 90

private func revealed(_ entry: ChatLog.Entry, at now: Date) -> Int {
    let beats = (entry.approach == nil ? 0 : 1) + (entry.steps?.count ?? 0)
    let age = now.timeIntervalSince(entry.date)
    guard age < revealWindow else { return beats }
    return min(beats, Int(age / stepPace))
}

/// Worm's reply: his words, then (one at a time, when it's new) how he set out
/// to answer and each step he took, in grey with a chevron.
struct WormReply: View {
    let entry: ChatLog.Entry
    let ink: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            let shown = revealed(entry, at: ctx.date)
            VStack(alignment: .leading, spacing: 9) {
                if !entry.text.isEmpty {
                    Text(entry.text)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(ink.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array(beats.prefix(shown).enumerated()), id: \.offset) { i, beat in
                    beatView(beat, latest: i == shown - 1 && shown < beats.count + 1 && ctx.date.timeIntervalSince(entry.date) < revealWindow)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.3), value: shown)
        }
        .padding(.vertical, 6)
    }

    private enum Beat { case approach(String), step(String) }

    private var beats: [Beat] {
        (entry.approach.map { [Beat.approach($0)] } ?? []) + (entry.steps ?? []).map(Beat.step)
    }

    @ViewBuilder private func beatView(_ beat: Beat, latest: Bool) -> some View {
        switch beat {
        case .approach(let text):
            Text(text)
                .font(.system(size: 15, weight: .regular, design: .rounded))
                .foregroundStyle(ink.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        case .step(let text):
            (Text(text) + Text("  ›").foregroundColor(ink.opacity(0.3)))
                .font(.system(size: 13, weight: latest ? .bold : .medium, design: .rounded))
                .foregroundStyle(ink.opacity(latest ? 0.85 : 0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Shows its content once the reply's steps have all appeared.
struct RevealAfterSteps<Content: View>: View {
    let entry: ChatLog.Entry
    @ViewBuilder var content: () -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            let beats = (entry.approach == nil ? 0 : 1) + (entry.steps?.count ?? 0)
            let done = revealed(entry, at: ctx.date) >= beats
                && ctx.date.timeIntervalSince(entry.date) >= Double(beats) * stepPace + 0.3
                || ctx.date.timeIntervalSince(entry.date) >= revealWindow
            Group {
                if done { content().transition(.scale(scale: 0.96).combined(with: .opacity)) }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: done)
        }
    }
}

/// The ask's result in the chat: a card for the page Worm made, with a few
/// covers, what it is, and how much is in it.
struct RequestCard: View {
    let batch: DeliveredBatch
    let ink: Color
    var onOpen: () -> Void

    private var kind: String {
        if batch.facet != nil { return "a new side of you" }
        if let subject = batch.subject { return subject.type == "artist" ? "an artist" : "an album" }
        return batch.requestKind == "playlist" ? "a playlist" : "a page for you"
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                covers
                VStack(alignment: .leading, spacing: 3) {
                    Text(kind)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(ink.opacity(0.45))
                    Text(batch.subject?.name ?? batch.facet?.name.lowercased() ?? batch.request ?? "for you")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(batch.songs.count == 1 ? "1 song" : "\(batch.songs.count) songs")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(ink.opacity(0.55))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(ink.opacity(0.35))
            }
            .padding(12)
            .background(ink.opacity(0.055), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 28)
        .accessibilityHint("Opens the page Worm made")
    }

    /// The subject's picture, or up to three covers fanned out.
    private var covers: some View {
        let urls = ([batch.subject?.imageUrl] + batch.songs.map(\.artwork)).compactMap { $0 }
            .compactMap(URL.init(string:)).prefix(3)
        return ZStack {
            ForEach(Array(urls.enumerated()).reversed(), id: \.offset) { i, url in
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { ink.opacity(0.08) }
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white, lineWidth: 1.5))
                    .rotationEffect(.degrees(Double(i) * 7))
                    .offset(x: CGFloat(i) * 6)
            }
            if urls.isEmpty {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ink.opacity(0.08))
                    .frame(width: 56, height: 56)
            }
        }
        .frame(width: 70, height: 60, alignment: .leading)
    }
}

/// The page Worm made for an ask: what they asked, how he went about it, what
/// he found (an artist, an album, a new side of them, or songs), and the steps
/// he took to get there.
struct RequestPageView: View {
    let batch: DeliveredBatch
    let ink: Color
    let paper: Color
    let playingSongKey: String?
    let isSaved: (FoundSong) -> Bool
    let onToggleSave: (FoundSong) -> Void
    let onTogglePreview: (FoundSong) -> Void
    let onOpenInSpotify: (FoundSong) -> Void
    var onPlaylist: (DeliveredBatch) -> Void = { _ in }
    var makingPlaylist = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(ink.opacity(0.6))
                            .frame(width: 34, height: 34)
                            .background(ink.opacity(0.07), in: Circle())
                    }
                    .accessibilityLabel("Close")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("you asked for")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(ink.opacity(0.45))
                    Text(batch.request ?? "something")
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let approach = batch.approach {
                        Text(approach)
                            .font(.system(size: 16, weight: .regular, design: .rounded))
                            .foregroundStyle(ink.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let facet = batch.facet {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("new side of you")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(ink.opacity(0.45))
                        Text(facet.name.lowercased())
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(ink)
                        Text(facet.summary)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(ink.opacity(0.65))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ink.opacity(0.055), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }

                if let subject = batch.subject {
                    SubjectCard(subject: subject, ink: ink)
                }

                if batch.requestKind == "playlist" {
                    Button { onPlaylist(batch) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: batch.playlistURL == nil ? "plus.circle.fill" : "arrow.up.right.circle.fill")
                            Text(makingPlaylist ? "making it…"
                                 : batch.playlistURL == nil ? "make it a spotify playlist" : "open the playlist in spotify")
                        }
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(paper)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(ink, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(makingPlaylist)
                }

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(batch.songs, id: \.self) { song in
                        FindRow(
                            song: song,
                            isPlaying: playingSongKey == FindsListView.key(song),
                            isSaved: isSaved(song),
                            ink: ink,
                            onToggleSave: { onToggleSave(song) },
                            onTogglePreview: { onTogglePreview(song) },
                            onOpenInSpotify: { onOpenInSpotify(song) }
                        )
                    }
                }

                if let steps = batch.steps, !steps.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("how i got here")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(ink.opacity(0.45))
                        ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                            Text(step)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(ink.opacity(0.55))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(paper.ignoresSafeArea())
    }
}
