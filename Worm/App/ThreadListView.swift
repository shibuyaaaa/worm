import SwiftUI

/// All of Worm's threads, like Messages: the dig he's on now pinned at the top,
/// then the conversations that started from asks (newest activity first), then
/// each past dig.
struct ThreadListView: View {
    let ink: Color
    let paper: Color
    let threads: [ChatLog.Thread]
    /// The last thing said in a thread, for its preview line.
    let lastLine: (String) -> String?
    /// Past deliveries, newest first.
    let pastDigs: [DeliveredBatch]
    let remaining: (Date) -> TimeInterval
    let onOpen: (WormHomeView.ThreadRef) -> Void

    var body: some View {
        List {
            Text("threads")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
                .padding(.top, 12)
                .row()

            row(icon: AnyView(WrigglingWorm(color: ink, eyeColor: paper).frame(width: 40, height: 30)),
                title: "today's dig",
                detail: AnyView(TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    Text(WormStatusBar.countdown(remaining(ctx.date)))
                }),
                ref: .currentDig)

            if !threads.isEmpty {
                section("conversations")
                ForEach(threads) { thread in
                    row(icon: AnyView(Image(systemName: "bubble.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.6))),
                        title: thread.title,
                        detail: AnyView(Text(lastLine(thread.id) ?? "")),
                        trailing: thread.updated.formatted(.relative(presentation: .named)),
                        ref: .ask(thread.id))
                }
            }

            if !pastDigs.isEmpty {
                section("past digs")
                ForEach(pastDigs) { batch in
                    row(icon: AnyView(Image(systemName: "shovel")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.6))),
                        title: "\(FindsListView.label(for: batch.date)) dig",
                        detail: AnyView(Text(batch.songs.map(\.title).prefix(3).joined(separator: ", "))),
                        trailing: batch.songs.count == 1 ? "1 find" : "\(batch.songs.count) finds",
                        ref: .pastDig(batch.id))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(paper.ignoresSafeArea())
    }

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(ink.opacity(0.45))
            .padding(.top, 14)
            .row()
    }

    private func row(icon: AnyView, title: String, detail: AnyView, trailing: String? = nil,
                     ref: WormHomeView.ThreadRef) -> some View {
        Button { onOpen(ref) } label: {
            HStack(spacing: 12) {
                icon
                    .frame(width: 44, height: 44)
                    .background(ink.opacity(0.05), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                        Spacer()
                        if let trailing {
                            Text(trailing)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(ink.opacity(0.4))
                        }
                    }
                    detail
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .foregroundStyle(ink.opacity(0.55))
                        .lineLimit(2)
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .row()
    }
}

private extension View {
    func row() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
