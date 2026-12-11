import SwiftUI

/// Everything Worm has found, under the live digging log. Oldest at the top,
/// each delivery under its date, and a new delivery lands at the bottom. Finds
/// never expire, so this only ever grows.
struct FindsListView: View {
    let batches: [DeliveredBatch]
    let playingSongKey: String?
    let ink: Color
    let isSaved: (FoundSong) -> Bool
    let onToggleSave: (FoundSong) -> Void
    let onDelete: (FoundSong) -> Void
    let onTogglePreview: (FoundSong) -> Void
    let onOpenInSpotify: (FoundSong) -> Void
    /// Make (or open) the Spotify playlist for an asked-for playlist batch.
    var onPlaylist: (DeliveredBatch) -> Void = { _ in }
    /// The batch whose playlist is being made right now.
    var makingPlaylistFor: String? = nil
    /// Room at the bottom for the floating tab bar.
    var bottomInset: CGFloat = 96

    var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(batches) { batch in
                    Text(Self.header(for: batch))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(ink.opacity(0.5))
                        .padding(.top, 18)
                        .padding(.bottom, 2)
                        .findListRow()

                    if let facet = batch.facet {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("new side of you: \(facet.name.lowercased())")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(ink)
                            Text(facet.summary)
                                .font(.system(size: 14, weight: .medium, design: .rounded))
                                .foregroundStyle(ink.opacity(0.62))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                        .findListRow()
                    }

                    if let subject = batch.subject {
                        SubjectCard(subject: subject, ink: ink)
                            .padding(.vertical, 4)
                            .findListRow()
                    }

                    if batch.requestKind == "playlist" {
                        Button { onPlaylist(batch) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: batch.playlistURL == nil ? "plus.circle.fill" : "arrow.up.right.circle.fill")
                                Text(makingPlaylistFor == batch.id ? "making it…"
                                     : batch.playlistURL == nil ? "make it a spotify playlist" : "open the playlist in spotify")
                            }
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(ink)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(ink.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(makingPlaylistFor == batch.id)
                        .padding(.vertical, 4)
                        .findListRow()
                    }

                    ForEach(batch.songs, id: \.self) { song in
                        FindRow(
                            song: song,
                            isPlaying: playingSongKey == Self.key(song),
                            isSaved: isSaved(song),
                            ink: ink,
                            onToggleSave: { onToggleSave(song) },
                            onTogglePreview: { onTogglePreview(song) },
                            onOpenInSpotify: { onOpenInSpotify(song) }
                        )
                        .findListRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { onDelete(song) } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                }
                Color.clear.frame(height: bottomInset).findListRow().id("finds-end")
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo("finds-end", anchor: .bottom) }
            .onChange(of: batches.last?.id) { _, _ in
                withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo("finds-end", anchor: .bottom) }
            }
        }
    }

    static func key(_ song: FoundSong) -> String { "\(song.title)|\(song.artist)" }

    /// "i've listened to 1,240 songs and found these", from the dig's real count;
    /// the date when a batch doesn't have one.
    static func header(for batch: DeliveredBatch) -> String {
        if let request = batch.request {
            return batch.requestKind == "facet" ? request.lowercased() : "you asked for \(request.lowercased())"
        }
        guard let count = batch.songsConsidered, count > 0 else { return label(for: batch.date) }
        let formatted = count.formatted(.number.grouping(.automatic))
        return "i've listened to \(formatted) songs and found these"
    }

    /// "today", "yesterday", or "dec 9", from a batch's yyyy-MM-dd date.
    static func label(for date: String) -> String {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let day = parser.date(from: String(date.prefix(10))) else { return date }
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "today" }
        if calendar.isDateInYesterday(day) { return "yesterday" }
        let out = DateFormatter()
        out.dateFormat = "MMM d"
        return out.string(from: day).lowercased()
    }
}

/// The tracks they've hearted, most recently saved first. Swiping across one
/// takes it off the list.
struct SavedListView: View {
    let songs: [FoundSong]
    let playingSongKey: String?
    let ink: Color
    let onUnsave: (FoundSong) -> Void
    let onTogglePreview: (FoundSong) -> Void
    let onOpenInSpotify: (FoundSong) -> Void
    var bottomInset: CGFloat = 96

    var body: some View {
        if songs.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "heart")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.3))
                Text("tap the heart on anything i find and it lands here")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(ink.opacity(0.42))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                Text(songs.count == 1 ? "1 saved" : "\(songs.count) saved")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.opacity(0.5))
                    .padding(.top, 8)
                    .findListRow()
                ForEach(songs, id: \.self) { song in
                    FindRow(
                        song: song,
                        isPlaying: playingSongKey == FindsListView.key(song),
                        isSaved: true,
                        ink: ink,
                        onToggleSave: { onUnsave(song) },
                        onTogglePreview: { onTogglePreview(song) },
                        onOpenInSpotify: { onOpenInSpotify(song) }
                    )
                    .findListRow()
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { onUnsave(song) } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
                Color.clear.frame(height: bottomInset).findListRow()
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
        }
    }
}

private extension View {
    /// A plain, full-width row on the paper background, no separators.
    func findListRow() -> some View {
        self
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// The artist or album a find came back with: its photo or cover, what it is,
/// why it's the answer, and a way into Spotify. Its songs follow as finds.
private struct SubjectCard: View {
    let subject: WormAPI.AskSubject
    let ink: Color
    @Environment(\.openURL) private var openURL

    private var isArtist: Bool { subject.type == "artist" }
    private var kicker: String {
        if isArtist { return "an artist" }
        return ["an album", subject.artist?.lowercased(), subject.year].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AsyncImage(url: subject.imageUrl.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill()
            } placeholder: { ink.opacity(0.08) }
            .frame(width: 76, height: 76)
            .clipShape(isArtist ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous)))

            VStack(alignment: .leading, spacing: 4) {
                Text(kicker)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.opacity(0.45))
                Text(subject.name)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !subject.why.isEmpty {
                    Text(subject.why)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(ink.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let url = subject.spotifyUrl.flatMap(URL.init(string:)) {
                    Button { openURL(url) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.right.circle.fill")
                            Text(isArtist ? "open the artist in spotify" : "open the album in spotify")
                        }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(ink.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(ink.opacity(0.055), in: UnevenRoundedRectangle(
            topLeadingRadius: 6, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous))
        .padding(.trailing, 28)
        .accessibilityElement(children: .contain)
    }
}

/// One find as a message from Worm: a compact bubble with the cover (tap to
/// play), the song, the artist and how big they are, and a one-line headline
/// for why. Tap the bubble for the full blurb.
private struct FindRow: View {
    let song: FoundSong
    let isPlaying: Bool
    let isSaved: Bool
    let ink: Color
    let onToggleSave: () -> Void
    let onTogglePreview: () -> Void
    let onOpenInSpotify: () -> Void
    @State private var expanded = false

    private var canPreview: Bool { song.previewURL.flatMap(URL.init(string:)) != nil }

    /// The longer reason: the blurb, or older picks' reasons.
    private var detail: String? {
        if let blurb = song.editorial?.blurb, !blurb.isEmpty { return blurb }
        let lines = [song.editorial?.forYou, song.editorial?.lineage].compactMap { $0 }.filter { !$0.isEmpty }
        if lines.count == 2 { return lines.joined(separator: "\n") }
        return [song.editorial?.because, song.why].compactMap { $0 }.first { !$0.isEmpty }
    }

    /// The one line on the bubble: the headline, else the first sentence of the reason.
    private var headline: String? {
        if let h = song.editorial?.headline, !h.isEmpty { return h }
        guard let detail else { return nil }
        let first = detail.split(whereSeparator: { ".!?\n".contains($0) }).first.map(String.init) ?? detail
        return first.trimmingCharacters(in: .whitespaces).lowercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    artwork
                        .frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    if canPreview {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 26, height: 26)
                            .background(Color.black.opacity(0.55), in: Circle())
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { if canPreview { onTogglePreview() } }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(isPlaying ? "Pause preview" : "Play preview")

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                    Text(([song.artist] + Self.stats(song.editorial)).joined(separator: " · "))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(ink.opacity(0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onToggleSave) {
                    Image(systemName: isSaved ? "heart.fill" : "heart")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSaved ? Color(red: 0.86, green: 0.2, blue: 0.27) : ink.opacity(0.55))
                        .frame(width: 30, height: 30)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: isSaved)
                .accessibilityLabel(isSaved ? "Remove from saved" : "Save")
                Button(action: onOpenInSpotify) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ink.opacity(0.55))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open in Spotify")
            }

            if let headline {
                Text(headline)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if expanded, let detail {
                Text(detail)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(ink.opacity(0.62))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .padding(12)
        .background(ink.opacity(0.055), in: UnevenRoundedRectangle(
            topLeadingRadius: 6, bottomLeadingRadius: 20, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous))
        .padding(.trailing, 28)   // a message from Worm sits to the left
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture { if detail != nil { withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() } } }
    }

    /// "12k followers", and how known the artist is, from Spotify's numbers.
    static func stats(_ e: FoundSongEditorial?) -> [String] {
        var out: [String] = []
        if let f = e?.artistFollowers {
            let n: String
            switch f {
            case 1_000_000...: n = String(format: "%.1fm", Double(f) / 1_000_000).replacingOccurrences(of: ".0m", with: "m")
            case 10_000...: n = "\(f / 1000)k"
            case 1000...: n = String(format: "%.1fk", Double(f) / 1000).replacingOccurrences(of: ".0k", with: "k")
            default: n = "\(f)"
            }
            out.append("\(n) followers")
        }
        if let p = e?.artistPopularity {
            out.append(p < 20 ? "barely known" : p < 45 ? "under the radar" : p < 70 ? "known" : "big")
        }
        return out
    }

    @ViewBuilder
    private var artwork: some View {
        if let asset = song.artwork, asset.hasPrefix("asset://") {
            Image(String(asset.dropFirst("asset://".count)))
                .resizable()
                .scaledToFill()
        } else if let artwork = song.artwork, let url = URL(string: artwork) {
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { placeholder }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(ink.opacity(0.06))
            Image(systemName: "music.note")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ink.opacity(0.4))
        }
    }
}
