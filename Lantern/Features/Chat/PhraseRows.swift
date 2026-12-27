import AVFoundation
import SwiftUI

/// Built-in phrases as an answer: the words to say, what they mean, and a
/// button that says them.
struct PhraseRows: View {
    let note: String?
    let lines: [PhraseLine]
    var isLarge = false

    var body: some View {
        VStack(alignment: .leading, spacing: isLarge ? 36 : Theme.Space.xl) {
            if let note, !isLarge {
                Text(note)
                    .font(Theme.Face.text)
                    .lineSpacing(5)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(lines) { PhraseRow(line: $0, isLarge: isLarge) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PhraseRow: View {
    @Environment(AppState.self) private var app
    let line: PhraseLine
    let isLarge: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: isLarge ? Theme.Space.s : 2) {
                Text(line.words)
                    .font((isLarge ? Theme.Face.title : Theme.Face.step).weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    // The right shapes for Japanese and Chinese, and VoiceOver
                    // in the right voice.
                    .environment(\.locale, Locale(identifier: line.voice))
                    .accessibilityLabel(Text(spoken))
                Text(line.english)
                    .font(isLarge ? Theme.Face.step : Theme.Face.text)
                    .foregroundStyle(Theme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if AVSpeechSynthesisVoice(language: line.voice) != nil {
                let isReading = app.speaker.reading == line.id
                Button {
                    isReading ? app.speaker.stop() : app.speaker.say(line.words, voice: line.voice, as: line.id)
                } label: {
                    Image(systemName: isReading ? "stop.fill" : "speaker.wave.2")
                        .font(Theme.Face.text.weight(.medium))
                        .foregroundStyle(isReading ? Theme.flameText : Theme.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityLabel(isReading ? "Stop" : "Say it aloud")
            }
        }
    }

    private var spoken: AttributedString {
        var words = AttributedString(line.words)
        words.languageIdentifier = line.voice
        return words
    }
}

/// The same phrases big enough to hand the device to someone.
struct PhrasePage: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let lines: [PhraseLine]

    var body: some View {
        ScrollView {
            PhraseRows(note: nil, lines: lines, isLarge: true)
                .padding(.horizontal, Theme.Space.page)
                .padding(.top, 84)
                .padding(.bottom, Theme.Space.xl)
                .readableColumn()
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(Theme.Face.text.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .controlGlass(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close")
            .padding(.horizontal, Theme.Space.page)
            .padding(.vertical, Theme.Space.m)
        }
        .background(Theme.background.ignoresSafeArea())
        .onDisappear { app.speaker.stop() }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #else
        .frame(width: 620, height: 600)
        #endif
    }
}
