import SwiftUI

/// The chat with Worm: everything he's found and everything said, oldest at the
/// top, newest at the bottom like Messages. Each daily batch arrives as a line
/// from Worm and then its songs; an ask shows as their message, his reply, and
/// what it brought back. Finds never expire, so this only ever grows.
struct FindsListView: View {
    let batches: [DeliveredBatch]
    /// The words in the chat (see ChatLog); nil shows finds only.
    var chat: ChatLog? = nil
    /// This dig's work so far (see WorkLog), shown after everything else.
    var work: (seeds: ResearchSeeds, digStart: Date)? = nil
    /// The very last thing in the thread: the worm at work.
    var footer: AnyView? = nil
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
                ForEach(Array(batches.enumerated()), id: \.element.id) { index, batch in
                    ForEach(chat?.loose(after: index == 0 ? nil : batches[index - 1].id) ?? []) { entry in
                        ChatBubble(entry: entry, ink: ink).findListRow()
                    }

                    let exchange = chat?.exchange(for: batch.id) ?? []
                    if exchange.isEmpty {
                        // A daily batch: Worm says what he did, then the songs.
                        ChatBubble(entry: .init(id: UUID(), role: .worm, text: Self.header(for: batch),
                                                date: .now, after: nil), ink: ink)
                            .padding(.top, 10)
                            .findListRow()
                    } else {
                        ForEach(exchange) { entry in
                            ChatBubble(entry: entry, ink: ink).findListRow()
                        }
                        .padding(.top, 6)
                    }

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
                // What's been said since the last batch, and orphans whose batch
                // was swiped away entirely.
                ForEach(trailingEntries) { entry in
                    ChatBubble(entry: entry, ink: ink).findListRow()
                }
                if let work {
                    WorkLog(ink: ink, seeds: work.seeds, digStart: work.digStart)
                        .padding(.top, 14)
                        .padding(.bottom, 4)
                        .findListRow()
                }
                if chat?.isReplying == true {
                    HStack {
                        TypingDots(color: ink.opacity(0.5))
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(ink.opacity(0.055), in: Capsule())
                        Spacer()
                    }
                    .padding(.vertical, 5)
                    .findListRow()
                    .transition(.opacity)
                }
                if let footer { footer.findListRow() }
                Color.clear.frame(height: bottomInset).findListRow().id("finds-end")
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo("finds-end", anchor: .bottom) }
            .onChange(of: batches.last?.id) { _, _ in
                withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo("finds-end", anchor: .bottom) }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chat?.entries.count) { _, _ in
                withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("finds-end", anchor: .bottom) }
            }
            .onChange(of: chat?.isReplying) { _, _ in
                withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("finds-end", anchor: .bottom) }
            }
        }
    }

    static func key(_ song: FoundSong) -> String { "\(song.title)|\(song.artist)" }

    /// Entries after the last batch, plus any not placed with a batch (say,
    /// one whose finds were all swiped away), in the order they were said.
    private var trailingEntries: [ChatLog.Entry] {
        guard let chat else { return [] }
        var placed = Set<UUID>()
        for (i, batch) in batches.enumerated() {
            chat.loose(after: i == 0 ? nil : batches[i - 1].id).forEach { placed.insert($0.id) }
            chat.exchange(for: batch.id).forEach { placed.insert($0.id) }
        }
        return chat.entries.filter { !placed.contains($0.id) }
    }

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
/// Saved, off the chat's heart: the tracks they hearted, and below them what
/// Worm remembers they told him (swipe one away to make him forget). A back
/// button returns to the chat.
struct SavedListView: View {
    let songs: [FoundSong]
    let playingSongKey: String?
    let ink: Color
    let onUnsave: (FoundSong) -> Void
    let onTogglePreview: (FoundSong) -> Void
    let onOpenInSpotify: (FoundSong) -> Void
    var notes: [WormMemory.Note] = []
    var onForget: (WormMemory.Note) -> Void = { _ in }
    var onBack: () -> Void = {}
    var bottomInset: CGFloat = 40

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Text("chat")
                    }
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink)
                    .frame(height: 44)
                }
                .buttonStyle(.plain)
                Spacer()
                Text("saved")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                Spacer()
                Color.clear.frame(width: 60, height: 44)
            }
            .padding(.horizontal, 16)

            List {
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
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .findListRow()
                } else {
                    sectionTitle(songs.count == 1 ? "1 saved" : "\(songs.count) saved")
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
                }

                if !notes.isEmpty {
                    sectionTitle("what i remember")
                        .padding(.top, 18)
                    ForEach(notes) { note in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(note.text)
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundStyle(ink.opacity(0.85))
                            Text(note.date.formatted(.relative(presentation: .named)))
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(ink.opacity(0.4))
                        }
                        .padding(.vertical, 6)
                        .findListRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { onForget(note) } label: {
                                Label("Forget", systemImage: "trash")
                            }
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

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(ink.opacity(0.5))
            .padding(.top, 8)
            .findListRow()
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


/// One line in the chat. Theirs sit on the right in ink; Worm's on the left,
/// in the same soft bubble as his finds. A photo or a Shazam match rides on
/// their message.
struct ChatBubble: View {
    let entry: ChatLog.Entry
    let ink: Color

    private var mine: Bool { entry.role == .user }

    var body: some View {
        HStack {
            if mine { Spacer(minLength: 48) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 6) {
                if let name = entry.photo, let image = ChatLog.photo(name) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 180, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if let heard = entry.heard {
                    HStack(spacing: 10) {
                        AsyncImage(url: heard.artwork.flatMap(URL.init(string:))) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Color.white.opacity(0.15) }
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(heard.title).font(.system(size: 14, weight: .bold, design: .rounded)).lineLimit(1)
                            Text(heard.artist).font(.system(size: 12, weight: .medium, design: .rounded)).opacity(0.75).lineLimit(1)
                        }
                    }
                    .foregroundStyle(Color.white)
                    .padding(10)
                    .background(ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if !entry.text.isEmpty {
                    Text(entry.text)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(mine ? Color.white : ink.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(mine ? ink : ink.opacity(0.055), in: UnevenRoundedRectangle(
                            topLeadingRadius: mine ? 18 : 6, bottomLeadingRadius: 18,
                            bottomTrailingRadius: 18, topTrailingRadius: mine ? 6 : 18, style: .continuous))
                }
            }
            if !mine { Spacer(minLength: 48) }
        }
        .padding(.vertical, 4)
    }
}
