import SwiftUI

/// "+": tell Worm anything. Asks for a playlist or a kind of track come back
/// as real tracks in the finds (and a Spotify playlist); anything else is a note
/// Worm keeps. Every ask goes into Worm's memory (WormMemory). The note goes into Worm's
/// memory (WormMemory), which rides along with every profile upload and steers
/// the next digs. Below the composer, everything Worm remembers; swipe one away
/// to make it forget.
struct WormNoteSheet: View {
    let memory: WormMemory
    let ink: Color
    let paper: Color
    /// The name they gave their worm.
    var wormName: String = "worm"
    /// Sends what they wrote; returns Worm's one-line reply.
    var onSend: (String) async -> String = { _ in "" }

    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var sending = false
    @State private var reply: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("what do you want to tell \(wormName)?")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(ink)
                        TextField("make me a playlist for…, find me…, less of…", text: $draft, axis: .vertical)
                            .font(.system(size: 16, weight: .regular, design: .rounded))
                            .lineLimit(3...8)
                            .focused($focused)
                            .padding(12)
                            .background(ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        if let reply {
                            Text(reply)
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundStyle(ink.opacity(0.75))
                                .transition(.opacity)
                        }
                        Button {
                            let text = draft
                            sending = true
                            Task {
                                let answer = await onSend(text)
                                sending = false
                                draft = ""
                                Haptics.success()
                                withAnimation { reply = answer }
                                try? await Task.sleep(for: .seconds(1.8))
                                dismiss()
                            }
                        } label: {
                            Text(sending ? "on it…" : "send")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(paper)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(ink, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .opacity(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                if !memory.notes.isEmpty {
                    Section {
                        ForEach(memory.notes) { note in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(note.text)
                                    .font(.system(size: 15, weight: .medium, design: .rounded))
                                    .foregroundStyle(ink.opacity(0.85))
                                Text(note.date.formatted(.relative(presentation: .named)))
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(ink.opacity(0.4))
                            }
                            .padding(.vertical, 4)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { memory.deleteNote(note) } label: {
                                    Label("Forget", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text("what i remember")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(ink.opacity(0.5))
                            .textCase(nil)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(ink.opacity(0.6))
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
        .presentationBackground(paper)
    }
}
