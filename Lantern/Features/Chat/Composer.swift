import PhotosUI
import SwiftUI

/// The input row in clear glass: a plus, the text, send or stop.
///
/// No "Done" bar over the keyboard: it stacked under the send arrow and read
/// as two buttons for one job. Swiping down on the conversation, or sending,
/// puts the keyboard away. On the Mac, Return sends and Shift-Return starts a
/// new line, and the cursor stays in the box after sending.
struct Composer: View {
    @Environment(AppState.self) private var app
    @Binding var draft: String
    var composing: FocusState<Bool>.Binding
    var showModels: () -> Void = {}
    @State private var pickedItem: PhotosPickerItem?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var showFileImporter = false

    private var canSend: Bool {
        !app.isBusy && app.readyForOffline && (app.pendingImage == nil || app.canLook)
            && (app.pendingImage != nil || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let picture = app.pendingImage {
                attachment(picture)
                    .padding(Theme.Space.s)
                    .transition(.opacity)
            }
            HStack(alignment: .bottom, spacing: 0) {
                pictureMenu
                TextField(app.pendingImage == nil ? "Ask Lantern" : "Ask about the photo", text: $draft, axis: .vertical)
                    .lineLimit(1 ... 6)
                    .textFieldStyle(.plain)
                    .font(Theme.Face.text)
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.flame)
                    .focused(composing)
                    .submitLabel(.send)
                    .onSubmit { if canSend { send() } }
                    #if os(macOS)
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) || press.modifiers.contains(.option) {
                            draft += "\n"
                        } else if canSend {
                            send()
                        }
                        return .handled
                    }
                    #endif
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                sendOrStop
            }
        }
        .padding(Theme.Space.xs)
        .controlGlass(RoundedRectangle(cornerRadius: Theme.Radius.composer, style: .continuous))
        .animation(Theme.Motion.settle, value: app.pendingImage == nil)
        .photosPicker(isPresented: $showLibrary, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) {
            guard let item = pickedItem else { return }
            Task {
                let image = await PickedPhoto.cgImage(from: item)
                await MainActor.run {
                    app.pendingImage = image
                    pickedItem = nil
                }
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showCamera) {
            CameraView { image in
                if let image { app.pendingImage = image }
            }
            .ignoresSafeArea()
        }
        #else
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result, let image = MacImageFile.cgImage(at: url) {
                app.pendingImage = image
            }
        }
        #endif
    }

    /// One button in one place. Only its symbol changes while a reply is written.
    private var sendOrStop: some View {
        let stops = app.isGenerating
        return Button { stops ? app.stop() : send() } label: {
            Image(systemName: stops ? "stop.fill" : "arrow.up")
                .font(.system(size: stops ? 13 : 17, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 36, height: 36)
                .background(Theme.accent, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!stops && !canSend)
        .opacity(stops || canSend ? 1 : 0.35)
        .accessibilityLabel(stops ? "Stop writing" : "Send")
        #if os(macOS)
        .help(stops ? "Stop (Command-Period)" : "Send (Return)")
        #endif
    }

    /// Take, choose or draw a picture. Each says what it is for.
    private var pictureMenu: some View {
        Menu {
            #if os(iOS)
            if CameraView.isAvailable {
                Button { showCamera = true } label: {
                    Label("Take a photo", systemImage: "camera")
                    Text("Ask about what is in front of you")
                }
            }
            #endif
            Button { showLibrary = true } label: {
                Label("Choose a photo", systemImage: "photo")
                Text("From your library")
            }
            #if os(macOS)
            Button { showFileImporter = true } label: { Label("Choose a file…", systemImage: "folder") }
            #endif
            Button {
                if app.canMakePictures {
                    app.makePicture(draft)
                    draft = ""
                } else {
                    showModels()
                }
            } label: {
                Label("Draw a picture", systemImage: "paintbrush")
                Text(app.canMakePictures ? "From the words you type" : "Needs a download first")
            }
            .disabled(app.canMakePictures && (app.isBusy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Add a photo")
        #if os(macOS)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .help("Add a photo")
        #endif
    }

    private func attachment(_ picture: CGImage) -> some View {
        HStack(spacing: Theme.Space.m) {
            CGImageView(image: picture)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            if let sees = app.visionEntry, app.canLook {
                Text("\(sees.displayName) will look at it")
                    .font(Theme.Face.note)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Button { app.pendingImage = nil } label: {
                Image(systemName: "xmark")
                    .font(Theme.Face.fine.weight(.bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove photo")
        }
    }

    private func send() {
        app.send(draft)
        draft = ""
        #if os(iOS)
        composing.wrappedValue = false
        #endif
    }
}
