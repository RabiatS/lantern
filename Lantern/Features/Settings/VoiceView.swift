import AVFoundation
import SwiftUI

/// Hear the voices on this device and choose one. Tapping a voice plays it.
/// Lantern's own natural voices come first, then the ones Apple provides.
struct VoiceView: View {
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var voices: [VoiceOption] = []
    /// The row last tapped; "" is the automatic one.
    @State private var played: String?
    @State private var sample = UUID()
    @State private var confirmDelete = false

    var body: some View {
        let speaker = app.speaker
        Form {
            naturalSection
            Section("Apple's voices") {
                if !app.voices.isInstalled {
                    row("Best on this \(Platform.product)", automatic, id: "", on: speaker.chosenVoice == nil)
                }
                ForEach(voices) { voice in
                    row(voice.name, voice.detail, id: voice.id, on: speaker.chosenVoice == voice.id)
                }
                DisclosureGroup("Get Apple's Premium voices") {
                    Text("Free from Apple, and close to a person. Look for ones marked Premium or Enhanced.")
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { step($0.offset + 1, $0.element) }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .formStyle(.grouped)
        .groupedPage("Voice")
        .onAppear {
            refresh()
            #if DEBUG
            switch LaunchArguments.value(for: "natural") {
            case "installed": app.voices.pretend(.installed)
            case "downloading": app.voices.pretend(.downloading(written: 140, total: 330, file: ""))
            default: break
            }
            #endif
        }
        .onChange(of: scenePhase) { if scenePhase == .active { refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification).receive(on: DispatchQueue.main)) { _ in refresh() }
        .onDisappear { speaker.stop() }
        .confirmationDialog("Delete the natural voices?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    await speaker.forgetNaturalVoice()
                    try? app.voices.remove()
                    if speaker.chosenVoice?.hasPrefix(NaturalVoice.prefix) == true { speaker.chosenVoice = nil }
                }
            }
        } message: {
            Text("Frees \(NaturalVoice.bundle.totalBytes.byteText). Apple's voices keep working.")
        }
    }

    @ViewBuilder
    private var naturalSection: some View {
        let verdict = app.isPreview ? .go : NaturalVoice.verdict(report: app.device)
        Section {
            switch app.voices.status {
            case .installed:
                ForEach(NaturalVoice.options) { voice in
                    row(voice.name, voice.detail, id: voice.id, on: NaturalVoice.option(chosen: app.speaker.chosenVoice)?.id == voice.id)
                }
                Button("Delete these voices", role: .destructive) { confirmDelete = true }.foregroundStyle(Theme.danger)
            case .notInstalled, .failed:
                Text("Six voices that sound like people. Download them once and they work offline, on this \(Platform.product).")
                if case .failed(let why) = app.voices.status {
                    Text(why).font(Theme.Face.note).foregroundStyle(Theme.danger)
                }
                if case .no(let why) = verdict {
                    Text(why).font(Theme.Face.note).foregroundStyle(Theme.muted)
                } else {
                    Button("Download \(NaturalVoice.bundle.totalBytes.byteText)") { app.getNaturalVoices() }
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.flame)
                }
            default:
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text(waitingForNetwork ? "Waiting for Wi-Fi" : "Downloading")
                    FillBar(part: app.voices.part)
                }
                .padding(.vertical, Theme.Space.xs)
                Button("Cancel") { app.voices.cancel() }
            }
        } header: {
            Text("Natural voices")
        } footer: {
            if app.voices.isInstalled {
                Text("Tap a voice to hear it. These read English. Other languages use Apple's voices.")
            } else {
                Text("The voice model is Kokoro, open and free, by hexgrad.")
            }
        }
    }

    private var waitingForNetwork: Bool {
        if case .waitingForNetwork = app.voices.status { true } else { false }
    }

    private var automatic: String {
        VoiceOption.pick(from: voices, for: AVSpeechSynthesisVoice.currentLanguageCode(), chosen: nil).map { "\($0.name), \($0.quality.label)" }
            ?? "Only basic voices so far"
    }

    /// Apple lets only the person start a voice download, so these have to be
    /// right. The page's name differs between system versions, and on iPhone
    /// Voices stays hidden until Speak Selection is on.
    private static let steps: [String] = {
        #if os(macOS)
        ["Open System Settings, Accessibility, then Read & Speak. Some versions call it Spoken Content.",
         "Click the info button beside System voice.",
         "Pick a voice and download it on Wi-Fi. Some are large.",
         "Come back here. It shows up in this list by itself."]
        #else
        ["Open the Settings app, Accessibility, then Read & Speak. Some versions call it Spoken Content.",
         "Turn on Speak Selection. Voices appears below it.",
         "Tap Voices, then your language. Download one on Wi-Fi. Some are large.",
         "Come back here. It shows up in this list by itself. You can turn Speak Selection off again."]
        #endif
    }()

    private func refresh() {
        // The app is in English and people write in their own language too.
        let own = AVSpeechSynthesisVoice.currentLanguageCode().prefix(2)
        voices = VoiceOption.installed().filter { $0.language.hasPrefix("en") || $0.language.hasPrefix(own) }
    }

    private func play(_ id: String) {
        let speaker = app.speaker
        if speaker.reading == sample, played == id { return speaker.stop() }
        speaker.chosenVoice = id.isEmpty ? nil : id
        played = id
        speaker.read(["Step 1. Press hard, directly on the cut. Use a clean cloth, and keep pressing."], as: sample)
    }

    private func row(_ title: String, _ detail: String, id: String, on: Bool) -> some View {
        let isPlaying = app.speaker.reading == sample && played == id
        return Button { play(id) } label: {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(Theme.Face.note)
                    .foregroundStyle(isPlaying ? Theme.flame : Theme.muted)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(Theme.ink)
                    Text(detail).font(Theme.Face.note).foregroundStyle(Theme.muted)
                }
                Spacer()
                if on {
                    Image(systemName: "checkmark").font(Theme.Face.text.weight(.bold)).foregroundStyle(Theme.flame)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityHint(isPlaying ? "Stops the sample" : "Uses this voice and plays a sample")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func step(_ number: Int, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Text("\(number)").fontWeight(.semibold).foregroundStyle(Theme.flame).frame(minWidth: 20)
            Text(words)
        }
        .accessibilityElement(children: .combine)
    }
}
