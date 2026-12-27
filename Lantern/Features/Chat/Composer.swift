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
    @State private var dictation = Dictation()
    /// What was typed before the microphone went on; spoken words follow it.
    @State private var typed = ""
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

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
                if !app.guidesOnly { pictureMenu } else { Color.clear.frame(width: Theme.Space.l, height: 1) }
                TextField(placeholder, text: $draft, axis: .vertical)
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
                if Dictation.isSupported, !app.isGenerating {
                    microphone.transition(.opacity)
                }
                sendOrStop
            }
        }
        .padding(Theme.Space.xs)
        .controlGlass(RoundedRectangle(cornerRadius: Theme.Radius.composer, style: .continuous))
        .animation(Theme.Motion.settle, value: app.pendingImage == nil)
        .onChange(of: dictation.words) { draft = SpokenWords.join(typed, dictation.words) }
        // Typing takes over from talking.
        .onChange(of: draft) { old, new in
            #if os(iOS)
            // The keyboard's send key types a new line in a box that can grow,
            // whatever it says on it. Take the line back and send.
            if let words = Draft.sendKey(from: old, to: new) {
                draft = words
                if canSend { send() }
                return
            }
            #endif
            if dictation.state == .listening, draft != SpokenWords.join(typed, dictation.words) {
                Task { await dictation.finish() }
            }
        }
        .onChange(of: scenePhase) { 
            guard scenePhase == .background else { return }
            app.speaker.stop()
            Task { await dictation.finish() }
        }
        // Asked some other way, such as tapping a suggested line.
        .onChange(of: app.isBusy) { if app.isBusy { Task { await dictation.finish() } } }
        .onDisappear { Task { await dictation.finish() } }
        .sensoryFeedback(.impact(weight: .light), trigger: dictation.isOn)
        .alert("Speaking is not available", isPresented: Binding(get: { dictation.problem != nil }, set: { if !$0 { dictation.problem = nil } }), presenting: dictation.problem) { problem in
            if problem == .microphoneOff { Button("Open Settings") { openURL(Self.microphoneSettings) } }
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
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

    private var placeholder: String {
        switch dictation.state {
        case .preparing: "One moment"
        case .fetching: "Getting speech ready, once"
        case .listening, .finishing: "Listening"
        case .idle: app.pendingImage == nil ? "Ask Lantern" : "Ask about the photo"
        }
    }

    /// Speak instead of typing. Orange while it listens, because orange means
    /// something here is live.
    private var microphone: some View {
        let isOn = dictation.isOn
        return Button {
            if isOn {
                Task { await dictation.finish() }
            } else {
                // It must not hear itself.
                app.speaker.stop()
                typed = draft
                dictation.start()
            }
        } label: {
            Image(systemName: isOn ? "waveform" : "mic")
                .font(.system(size: 18, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.variableColor.iterative, isActive: dictation.state == .listening)
                .foregroundStyle(isOn ? Theme.flameText : Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(dictation.state == .finishing || app.isBusy)
        .accessibilityLabel(isOn ? "Stop listening" : "Speak your question")
        .accessibilityHint(isOn ? "" : "Your voice stays on this \(Platform.device)")
        #if os(macOS)
        .help(isOn ? "Stop listening" : "Speak your question. Your voice stays on this Mac.")
        #endif
    }

    #if os(macOS)
    private static let microphoneSettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
    #else
    private static let microphoneSettings = URL(string: UIApplication.openSettingsURLString)!
    #endif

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
        if dictation.isOn {
            // Wait for the last words, then send them with the rest.
            Task {
                await dictation.finish()
                if canSend { sendDraft() }
            }
        } else {
            sendDraft()
        }
    }

    private func sendDraft() {
        app.send(draft)
        draft = ""
        #if os(iOS)
        composing.wrappedValue = false
        #endif
    }
}

nonisolated enum Draft {
    /// What to send, when the only thing typed was the keyboard's send key: one
    /// new line anywhere in the text, perhaps with the last word corrected as
    /// it was pressed. Pasted text with lines in it is left alone.
    static func sendKey(from old: String, to new: String) -> String? {
        let before = Array(old.unicodeScalars), after = Array(new.unicodeScalars)
        if after.count == before.count + 1 {
            let place = zip(before, after).prefix { $0 == $1 }.count
            if after[place] == "\n", after[(place + 1)...].elementsEqual(before[place...]) { return old }
        }
        guard new.last == "\n", !old.isEmpty else { return nil }
        let words = String(new.dropLast())
        func parts(_ text: String) -> [Substring] { text.split(separator: " ", omittingEmptySubsequences: false) }
        let was = parts(old), now = parts(words)
        guard was.count == now.count, was.dropLast() == now.dropLast(), let typed = was.last, let corrected = now.last,
              !typed.isEmpty, !corrected.isEmpty, !corrected.contains("\n"), abs(typed.count - corrected.count) <= 3 else { return nil }
        return words
    }
}
