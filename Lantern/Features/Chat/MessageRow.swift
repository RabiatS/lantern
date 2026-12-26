import SwiftUI

/// One message. The row for the reply being written reads the streaming text
/// from the app state, so it is the only row that redraws while tokens arrive.
struct MessageRow: View {
    @Environment(AppState.self) private var app
    let message: ChatMessage

    var body: some View {
        switch message.role {
        case .system:
            Text(message.text)
                .font(Theme.Face.note)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .user:
            QuestionBubble(text: message.text, picture: message.imageName.flatMap { app.images.load($0) })
        case .assistant:
            let isStreaming = app.streamingMessageId == message.id
            Reply(
                message: message,
                text: isStreaming ? (app.streamingText ?? "") : message.text,
                isStreaming: isStreaming)
        }
    }
}

/// What the person asked: a quiet bubble on the right, the photo above it.
private struct QuestionBubble: View {
    @Environment(AppState.self) private var app
    let text: String
    let picture: CGImage?

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if let picture {
                CGImageView(image: picture)
                    .frame(width: 270, height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            }
            Text(MarkdownLite.attributed(text))
                .font(Theme.Face.text)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, 11)
                .background(Theme.fill, in: RoundedRectangle(cornerRadius: Theme.Radius.bubble, style: .continuous))
                .selectableOnMac()
                .contextMenu { MessageMenu(text: text, stats: nil) }
        }
        .padding(.leading, 64)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// The answer: words on plain ground, no bubble. Numbered steps get the number
/// in the light's colour and the thing to do in larger type.
private struct Reply: View {
    @Environment(AppState.self) private var app
    let message: ChatMessage
    let text: String
    let isStreaming: Bool
    @State private var showSteps = false
    @State private var showGuide = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if let name = message.imageName, let picture = app.images.load(name) {
                CGImageView(image: picture)
                    .frame(maxWidth: 340, maxHeight: 340)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                    .contextMenu {
                        Button("Copy picture", systemImage: "doc.on.doc") { Clipboard.copy(picture) }
                    }
            }
            ReplyText(text: text, isStreaming: isStreaming)
                .contextMenu { if !isStreaming { MessageMenu(text: text, stats: message.stats) } }
            if !isStreaming {
                let passages = app.passages(for: message)
                // Beside a guide, the steps are the guide's own sentences.
                let steps = passages.first.map { ReplyBlocks.steps(fromGuide: $0.text) }
                    ?? (app.persona.guide == nil ? ReplyBlocks.steps(in: text) : [])
                if steps.count > 1 {
                    Button { showSteps = true } label: {
                        HStack(spacing: 6) {
                            Text("One step at a time")
                            Image(systemName: "chevron.right").font(Theme.Face.fine.weight(.bold))
                        }
                        .font(Theme.Face.text.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(RowButtonStyle())
                    .stepCover(isPresented: $showSteps) {
                        StepView(title: passages.first?.title ?? app.persona.title, steps: steps,
                                 origin: passages.isEmpty ? nil : "From the guide",
                                 offersCall: Emergency.reason(for: app.persona) != nil)
                    }
                }
                if let sources = message.sources, !sources.isEmpty {
                    Button { showGuide = true } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Label(sourceLine(sources), systemImage: "book.closed")
                                .multilineTextAlignment(.leading)
                            Image(systemName: "chevron.right").font(Theme.Face.fine.weight(.bold))
                        }
                        .font(Theme.Face.note)
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(RowButtonStyle())
                    .disabled(passages.isEmpty)
                    .accessibilityHint("Opens the guide's own words")
                    .sheet(isPresented: $showGuide) {
                        GuidePages(title: "\(app.persona.title) guide", passages: passages)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sourceLine(_ sources: [String]) -> String {
        "\(app.persona.guide?.title ?? "Written") guide: \(sources.prefix(3).joined(separator: ", "))"
    }
}

/// The passages a reply was written from, as they were reviewed.
struct GuidePages: View {
    let title: String
    let passages: [Passage]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    ForEach(passages) { passage in
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Text(passage.title)
                                .font(Theme.Face.lead.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                                .accessibilityAddTraits(.isHeader)
                            Text(passage.text)
                                .font(Theme.Face.text)
                                .lineSpacing(4)
                                .foregroundStyle(Theme.ink)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.page)
                .padding(.vertical, Theme.Space.l)
                .readableColumn()
            }
            .ground()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 620, height: 600)
        #endif
    }
}

struct ReplyText: View {
    let text: String
    var isStreaming = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.page) {
            let blocks = isStreaming ? ReplyBlocks.parse(writing: text) : ReplyBlocks.parse(text)
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                let isGrowing = isStreaming && index == blocks.count - 1
                switch block {
                case .text(let words):
                    growing(words, isGrowing)
                        .font(Theme.Face.text)
                        .lineSpacing(5)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                case .step(let step):
                    StepRow(step: step, isGrowing: isGrowing)
                }
            }
        }
        .selectableOnMac()
    }
}

/// Text that more words may join. The system moves a word down so that a last
/// line never holds just one, then moves it back when the next arrives. Hard
/// spaces after the last word keep that line full until the reply is done.
private func growing(_ words: String, _ isGrowing: Bool) -> Text {
    let text = MarkdownLite.attributed(words)
    return Text(isGrowing ? text + AttributedString(String(repeating: "\u{A0}", count: 30)) : text)
}

private struct StepRow: View {
    let step: ReplyStep
    let isGrowing: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Text("\(step.number)")
                .font(Theme.Face.step.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.flameText)
                .frame(minWidth: 18, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                if !step.head.isEmpty {
                    growing(step.head, isGrowing && step.detail.isEmpty)
                        .font(Theme.Face.step.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
                if !step.detail.isEmpty {
                    growing(step.detail, isGrowing)
                        .font(Theme.Face.text)
                        .foregroundStyle(step.head.isEmpty ? Theme.ink : Theme.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MessageMenu: View {
    @Environment(AppState.self) private var app
    let text: String
    let stats: GenerationStats?

    var body: some View {
        Button("Copy", systemImage: "doc.on.doc") { Clipboard.copy(text) }
        Button("Remember this", systemImage: "person.crop.circle.badge.plus") {
            app.profile.remember(text)
            app.profileChanged()
        }
        if let stats {
            Section { Text(AppState.statsLine(stats)) }
        }
    }
}

private extension View {
    /// Selectable on the Mac, where people drag across text to copy part of
    /// it. Left off on the phone, where it made scrolling stutter.
    @ViewBuilder
    func selectableOnMac() -> some View {
        #if os(macOS)
        textSelection(.enabled)
        #else
        self
        #endif
    }

    @ViewBuilder
    func stepCover(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }
}
