import SwiftUI

/// The conversation itself, shared by the phone screen and the Mac window.
struct ChatTranscript: View {
    @Environment(AppState.self) private var app
    /// Keeps the last message in view as the keyboard rises. Zero on the Mac.
    var keyboardHeight: CGFloat = 0

    /// The question above the last reply, when that reply is a page of the guide.
    private var guidePageQuestion: UUID? {
        let messages = app.current.messages
        guard messages.count > 1, let last = messages.last, last.role == .assistant,
              last.stats == nil, last.sources?.isEmpty == false, !last.text.hasPrefix("(no reply:") else { return nil }
        return messages[messages.count - 2].id
    }

    /// The anchor matters: without one the system also scrolls sideways, to
    /// bring the marker to the screen's edge, and the page loses its margin.
    private func toBottom(_ proxy: ScrollViewProxy) {
        proxy.scrollTo("bottom", anchor: .bottom)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Space.xl) {
                    if app.current.messages.isEmpty {
                        HelperStart(persona: app.persona) { app.send($0) }
                    }
                    let firstAsk = app.current.messages.first?.id
                    ForEach(app.current.messages) { message in
                        MessageRow(message: message).id(message.id)
                        if message.id == firstAsk, let reason = Emergency.reason(for: app.persona) {
                            EmergencyCard(reason: reason)
                        }
                    }
                    if !app.isBusy, let last = app.current.messages.last, last.role == .assistant {
                        FollowUpRows(reply: last.text, persona: app.persona)
                            .transition(.opacity)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, Theme.Space.page)
                .padding(.top, Theme.Space.m)
                .readableColumn()
                .animation(Theme.Motion.settle, value: app.isBusy)
            }
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .softEdges()
            .onAppear { toBottom(proxy) }
            .onChange(of: app.current.id) { toBottom(proxy) }
            .onChange(of: app.current.messages.count) {
                withAnimation(Theme.Motion.settle) { toBottom(proxy) }
            }
            .onChange(of: app.streamingText) { toBottom(proxy) }
            .onChange(of: app.isBusy) {
                withAnimation(Theme.Motion.settle) {
                    // A guide page arrives whole, so start at its first step.
                    // Written replies were read as they came: stay at the end.
                    if !app.isBusy, let question = guidePageQuestion {
                        proxy.scrollTo(question, anchor: .top)
                    } else {
                        toBottom(proxy)
                    }
                }
            }
            // Only as it rises: going down must not move a page being read.
            .onChange(of: keyboardHeight) { old, new in if new > old { toBottom(proxy) } }
        }
    }
}

/// Answers to tap instead of type, under the last reply.
private struct FollowUpRows: View {
    @Environment(AppState.self) private var app
    let reply: String
    let persona: Persona

    var body: some View {
        let lines = FollowUps.after(reply, persona: persona)
        if !lines.isEmpty {
            VStack(spacing: 0) {
                ForEach(lines, id: \.self) { line in
                    PromptRow(text: line) { app.send(line) }
                }
                Hairline()
            }
        }
    }
}

extension View {
    /// Let words fade under the floating controls where the system can do it.
    @ViewBuilder
    func softEdges() -> some View {
        if #available(iOS 26, macOS 26, *) {
            scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }
}
