import SwiftUI
import UIKit
import ShazamKit

/// The bottom of the chat: type to Worm, take a photo, Shazam what's playing,
/// and the heart for saved tracks. Replaces the worm / saved / + tab bar and
/// the "+" sheet.
struct ChatComposer: View {
    let ink: Color
    let paper: Color
    var wormName: String = "worm"
    var isBusy: Bool = false
    /// Words, a photo, or both.
    var onSend: (String, UIImage?) -> Void
    /// A song Shazam heard.
    var onHeard: (ChatLog.Entry.Heard) -> Void
    var onSaved: () -> Void

    @State private var draft = ""
    @State private var photo: UIImage?
    @State private var showCamera = false
    @State private var listening = false
    @State private var shazamNote: String?
    @FocusState private var focused: Bool

    private var canSend: Bool {
        !isBusy && (photo != nil || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let shazamNote {
                Text(shazamNote)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(ink.opacity(0.6))
                    .padding(.horizontal, 14)
                    .transition(.opacity)
            }
            if let photo {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button { withAnimation { self.photo = nil } } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white, ink.opacity(0.7))
                    }
                    .offset(x: 6, y: -6)
                    .accessibilityLabel("Remove photo")
                }
                .padding(.leading, 8)
                .transition(.scale.combined(with: .opacity))
            }

            HStack(spacing: 8) {
                iconButton(listening ? "waveform" : "shazam.logo", label: "Shazam a song", active: listening) {
                    Task { await shazam() }
                }
                iconButton("camera", label: "Take a photo") { showCamera = true }

                HStack(spacing: 6) {
                    TextField("tell \(wormName) anything", text: $draft,
                              prompt: Text("tell \(wormName) anything").foregroundStyle(ink.opacity(0.4)),
                              axis: .vertical)
                        .font(.system(size: 16, design: .rounded))
                        .foregroundStyle(ink)   // always ink on paper, even in dark mode
                        .tint(ink)
                        .lineLimit(1...5)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit(send)
                    if canSend {
                        Button(action: send) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(paper)
                                .frame(width: 30, height: 30)
                                .background(ink, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Send")
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 5)
                .padding(.vertical, 5)
                .frame(minHeight: 40)
                .background(ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                iconButton("heart", label: "Saved tracks", action: onSaved)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(paper.opacity(0.96))
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: canSend)
        .animation(.easeOut(duration: 0.2), value: shazamNote)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                withAnimation { photo = image }
                focused = true
            }
            .ignoresSafeArea()
        }
    }

    private func iconButton(_ symbol: String, label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.impact(.light)
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .symbolEffect(.variableColor.iterative, isActive: active)
                .foregroundStyle(active ? paper : ink.opacity(0.75))
                .frame(width: 40, height: 40)
                .background(active ? ink : ink.opacity(0.06), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func send() {
        guard canSend else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        onSend(text, photo)
        draft = ""
        withAnimation { photo = nil }
    }

    /// Listen for up to ~12s; a match becomes their message.
    private func shazam() async {
        guard !listening else { return }
        listening = true
        shazamNote = "listening…"
        defer { listening = false }
        let session = SHManagedSession()
        switch await session.result() {
        case .match(let match):
            shazamNote = nil
            guard let item = match.mediaItems.first, let title = item.title else { return }
            Haptics.success()
            onHeard(.init(title: title, artist: item.artist ?? "", artwork: item.artworkURL?.absoluteString))
        case .noMatch:
            shazamNote = "couldn't make that one out. try again closer to the speaker"
        case .error(let error, _):
            shazamNote = "shazam isn't working yet: \(error.localizedDescription.lowercased())"
        }
        if shazamNote != nil {
            try? await Task.sleep(for: .seconds(3.5))
            shazamNote = nil
        }
    }
}

/// The system camera (or the photo library where there's no camera).
struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPick(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
