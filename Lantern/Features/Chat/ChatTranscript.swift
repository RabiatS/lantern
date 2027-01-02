import SwiftUI

/// The conversation itself, shared by the phone screen and the Mac window.
///
/// A question goes to the top of the page once, and its reply is written below
/// it. Nothing moves after that: the last turn is always at least a page tall,
/// so there is room for the reply before it is written, and a finished reply
/// adds its buttons without pushing anything. Following the last word instead
/// moved the page dozens of times a reply, away from whoever was reading.
struct ChatTranscript: View {
    @Environment(AppState.self) private var app
    /// Keeps the end of a long reply in view as the keyboard rises. Zero on the Mac.
    var keyboardHeight: CGFloat = 0
    /// The page between the bars above and below.
    @State private var pageHeight: CGFloat = 0
    /// Points of conversation out of sight below.
    @State private var hiddenBelow: CGFloat = 0
    /// Asked for with the arrow: stay with the last word until the reply ends
    /// or a finger says otherwise.
    @State private var follows = false

    var body: some View {
        let turns = Turn.all(in: app.current.messages)
        ScrollViewReader { proxy in
            ScrollView {
                // Not lazy: a lazy stack guesses the height of what is off
                // screen, and the page jumps when it finds out.
                VStack(alignment: .leading, spacing: 0) {
                    if turns.isEmpty {
                        HelperStart(persona: app.persona) { app.send($0) }
                            .padding(.top, Theme.Space.m)
                    }
                    ForEach(turns) { turn in
                        TurnView(turn: turn, isFirst: turn.id == turns.first?.id, isLast: turn.id == turns.last?.id)
                            .frame(minHeight: turn.id == turns.last?.id ? pageHeight : nil, alignment: .top)
                            .id(turn.id)
                    }
                    // The anchor on the way here matters: without one the
                    // system also scrolls sideways and the page loses its margin.
                    Color.clear.frame(height: 0).id("bottom")
                }
                .padding(.horizontal, Theme.Space.page)
                .readableColumn()
            }
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .softEdges()
            .mask { PageMask() }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { old, new in
                pageHeight = new
                if old == 0 { proxy.scrollTo(turns.last?.id, anchor: .top) }
            }
            .onScrollGeometryChange(for: CGFloat.self) { page in
                // Whole steps, so this does not redraw for every point scrolled.
                ((page.contentSize.height - page.visibleRect.maxY + page.contentInsets.bottom) / 20).rounded() * 20
            } action: { _, below in hiddenBelow = below }
            .onScrollPhaseChange { _, phase in if phase == .interacting { follows = false } }
            .onAppear { proxy.scrollTo(turns.last?.id, anchor: .top) }
            .onChange(of: app.current.id) {
                follows = false
                proxy.scrollTo(turns.last?.id, anchor: .top)
            }
            .onChange(of: turns.last?.id) { old, new in
                guard old != nil, let new else { return }
                follows = false
                withAnimation(Theme.Motion.settle) { proxy.scrollTo(new, anchor: .top) }
            }
            .onChange(of: app.streamingText) { if follows { proxy.scrollTo("bottom", anchor: .bottom) } }
            .onChange(of: app.isBusy) { if !app.isBusy { follows = false } }
            // Only as it rises, and only from the end of the page: going down,
            // or reading further up, must not move anything.
            .onChange(of: keyboardHeight) { old, new in
                if new > old, hiddenBelow <= 20 { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .overlay(alignment: .bottomTrailing) {
                if hiddenBelow > 60, !turns.isEmpty, !follows {
                    ToTheEndButton {
                        follows = app.isGenerating
                        withAnimation(Theme.Motion.settle) { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .padding(.bottom, Theme.Space.s)
                    .padding(.trailing, Theme.Space.l)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: hiddenBelow > 60)
        }
    }
}

/// A question and everything said until the next one.
nonisolated struct Turn: Identifiable, Equatable {
    let id: UUID
    var messages: [ChatMessage]

    static func all(in messages: [ChatMessage]) -> [Turn] {
        messages.reduce(into: []) { turns, message in
            if message.role == .user || turns.isEmpty {
                turns.append(Turn(id: message.id, messages: [message]))
            } else {
                turns[turns.count - 1].messages.append(message)
            }
        }
    }
}

private struct TurnView: View {
    @Environment(AppState.self) private var app
    let turn: Turn
    let isFirst: Bool
    let isLast: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            ForEach(turn.messages) { message in
                MessageRow(message: message)
                if isFirst, message.id == turn.id, !turn.messages.contains(where: { $0.callsForHelp == true }), let reason = Emergency.reason(for: app.persona) {
                    EmergencyCard(reason: reason)
                }
            }
            if isLast {
                VStack(spacing: 0) {
                    if !app.isBusy, let last = turn.messages.last, last.role == .assistant {
                        FollowUpRows(message: last, persona: app.persona)
                            .transition(.opacity)
                    }
                }
                .animation(Theme.Motion.settle, value: app.isBusy)
            }
        }
        .padding(.top, Theme.Space.m)
        // The last words rest clear of the fade above the bar.
        .padding(.bottom, isLast ? PageMask.fade + Theme.Space.s : Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Words fade out just above the bar at the bottom and never show behind it.
/// A mask, so the writing glow stays whole underneath.
private struct PageMask: View {
    static let fade: CGFloat = 28

    var body: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.fade)
        }
        // Past the page on the other sides, under the bar at the top.
        .padding(.top, -400)
        .padding(.horizontal, -100)
    }
}

private struct ToTheEndButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.down")
                .font(Theme.Face.text.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                // Solid: words passing under glass here were hard to read.
                .background(Theme.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Go to the end")
    }
}

/// Answers to tap instead of type, under the last reply.
private struct FollowUpRows: View {
    @Environment(AppState.self) private var app
    let message: ChatMessage
    let persona: Persona

    var body: some View {
        let lines = (app.guidesOnly || message.callsForHelp != nil ? [] : FollowUps.after(message.text, persona: persona))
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
