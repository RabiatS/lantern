import SwiftUI

/// Everything under the conversation: one note at most, the writing line and
/// the composer.
struct ChatBottomBar: View {
    @Environment(AppState.self) private var app
    @Binding var draft: String
    var composing: FocusState<Bool>.Binding
    /// Open the screen where a model that sees photos can be fetched.
    var showModels: () -> Void = {}

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            MomentNote(showModels: showModels)
            if app.isGenerating {
                WritingLine(speed: app.live?.tokensPerSecond ?? 0)
                    .transition(.opacity)
            }
            Composer(draft: $draft, composing: composing, showModels: showModels)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, Theme.Space.s)
        .readableColumn(Theme.columnWidth + 60)
        .frame(maxWidth: .infinity)
        .background {
            // Words scroll out of sight behind the composer instead of
            // reappearing below it. The writing glow takes its place.
            LinearGradient(stops: [.init(color: Theme.background.opacity(0), location: 0),
                                   .init(color: Theme.background, location: 0.6)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(app.isGenerating || app.isHome ? 0 : 1)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .animation(Theme.Motion.settle, value: app.isGenerating)
    }
}

private struct WritingLine: View {
    let speed: Double

    var body: some View {
        HStack {
            Text(speed > 0 ? "Writing on this \(Platform.product)" : "Reading your question")
            Spacer()
            if speed > 0 {
                Text("\(Int(speed.rounded())) tokens a second")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .font(Theme.Face.note.weight(.medium))
        .foregroundStyle(Theme.flameText)
        .padding(.horizontal, Theme.Space.s)
        .accessibilityElement(children: .combine)
    }
}

/// The one thing worth saying right now, above the composer. One at a time,
/// most pressing first, each with its way out.
private struct MomentNote: View {
    @Environment(AppState.self) private var app
    let showModels: () -> Void

    var body: some View {
        Group {
            if let progress = app.pictureProgress {
                NoteCard(symbol: "paintbrush", title: progress, detail: "The words model steps aside until it is done.", action: "Stop") { app.stopDrawing() }
            } else if let error = app.lastError {
                NoteCard(symbol: "exclamationmark.circle", tint: Theme.danger, title: "That did not work", detail: error)
            } else if app.pendingImage != nil, !app.canLook {
                if app.usingApple {
                    NoteCard(symbol: "photo", title: "Apple's model cannot see photos here", detail: "Switch to a Lantern model to ask about one.", action: "Switch") { app.backend = .lantern }
                } else {
                    NoteCard(symbol: "photo", title: "No model here sees photos", detail: "One that does is a download away.", action: "Get", run: showModels)
                }
            } else if app.isCompacting {
                NoteCard(symbol: "text.append", title: "Shortening the chat", detail: "Older messages become a summary. You keep the full text.")
            } else if let context = app.context, context.isHigh, !app.isBusy {
                NoteCard(symbol: "text.append", title: "This chat is almost full", detail: "Shorten it and Lantern keeps the gist.", action: "Shorten") { app.compact() }
            } else if app.unloadedByPressure {
                NoteCard(symbol: "memorychip", title: "Lantern made room", detail: "Your next message takes a moment longer.")
            } else if let live = app.live, live.memory.thermalState == .serious || live.memory.thermalState == .critical {
                NoteCard(symbol: "thermometer.medium", title: "This \(Platform.product) is hot", detail: "Replies slow down until it cools.")
            } else if !app.readyForOffline, app.downloadPart(of: app.selectedEntry) == nil {
                NoteCard(symbol: "arrow.down.circle", title: "No model is ready", detail: "Get one while you have Wi-Fi.", action: "Get", run: showModels)
            }
        }
        .transition(.opacity)
    }
}

struct NoteCard: View {
    let symbol: String
    var tint: Color = Theme.flame
    let title: String
    let detail: String
    var action: String?
    var run: () -> Void = {}

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(Theme.Face.step)
                .foregroundStyle(tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.Face.text.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(Theme.Face.note)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let action {
                Button(action, action: run).buttonStyle(SmallButtonStyle())
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Theme.Space.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}
