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
    @State private var selecting = false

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
                .contextMenu { MessageMenu(text: text, stats: nil) { selecting = true } }
                .selectSheet(isPresented: $selecting, text: text)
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
    @State private var selecting = false
    @State private var sharing = false
    @Environment(\.dynamicTypeSize) private var typeSize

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
            Group {
                if let phrases = message.phrases, !phrases.isEmpty {
                    PhraseRows(note: phraseNote, lines: phrases)
                } else {
                    ReplyText(text: text, isStreaming: isStreaming)
                }
            }
                // The gaps between lines count too when it is held.
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // Lifted by a hold, it is a solid sheet, not words over words.
                .padding(Theme.Space.m)
                .background(isStreaming ? .clear : Theme.background)
                .liftedShape()
                .padding(-Theme.Space.m)
                .contextMenu { if !isStreaming { MessageMenu(text: text, stats: message.stats, readAloud: menuReadAloud, share: { sharing = true }) { selecting = true } } }
                .selectSheet(isPresented: $selecting, text: text)
                .sheet(isPresented: $sharing) { ShareAnswerView(answer: sharedAnswer) }
            if !isStreaming {
                let passages = app.passages(for: message)
                // Beside a guide, the steps are the guide's own sentences.
                let steps = passages.first.map { ReplyBlocks.steps(fromGuide: $0.text) }
                    ?? (app.persona.guide == nil && message.phrases == nil ? ReplyBlocks.steps(in: text) : [])
                if message.phrases != nil {
                    phraseActions
                } else if steps.count > 1 || app.current.messages.last?.id == message.id {
                    let row = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                        : AnyLayout(HStackLayout(spacing: Theme.Space.page))
                    row {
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
                                StepView(title: passages.first?.title ?? helper.title, steps: steps,
                                         origin: passages.isEmpty ? nil : "From the guide",
                                         offersCall: Emergency.reason(for: helper) != nil)
                            }
                        }
                        if !SpokenReply.lines(of: text).isEmpty {
                            ReadAloudButton(isReading: app.speaker.reading == message.id) { readAloud() }
                            // At the edge, so it stays put when "Read aloud" becomes "Stop".
                            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                            Button { sharing = true } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .font(Theme.Face.text.weight(.medium))
                                    .foregroundStyle(Theme.ink)
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(RowButtonStyle())
                            .accessibilityLabel("Share")
                        }
                    }
                }
                if needsCare {
                    Text("Written by the AI model. It can be wrong.")
                        .font(Theme.Face.note)
                        .foregroundStyle(Theme.muted)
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
                        GuidePages(title: "\(helper.title) guide", passages: passages)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var helper: Persona { app.helper(for: message) }

    /// Only a page shown word for word is the guide speaking. What the model
    /// wrote beside it is not.
    private var isGuidePage: Bool {
        app.passages(for: message).first.map { ReplyBlocks.numbered(fromGuide: $0.text) == text } ?? false
    }

    /// Beside the built-in phrases, a model's own must not look checked.
    private var needsCare: Bool {
        guard message.phrases == nil, !app.guidesOnly, !isGuidePage, !text.isEmpty, !text.hasPrefix("(no reply"), message.imageName == nil else { return false }
        let messages = app.current.messages
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return false }
        let asked = messages[..<index].filter { $0.role == .user }.map(\.text)
        return asked.last.map { Phrasebook.needsCare($0, after: asked.dropLast()) } ?? false
    }

    @ViewBuilder
    private var phraseActions: some View {
        if let phrases = message.phrases, !phrases.isEmpty {
            HStack(spacing: 0) {
                Button { showSteps = true } label: {
                    HStack(spacing: 6) {
                        Text("Show it large")
                        Image(systemName: "chevron.right").font(Theme.Face.fine.weight(.bold))
                    }
                    .font(Theme.Face.text.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
                }
                .buttonStyle(RowButtonStyle())
                .stepCover(isPresented: $showSteps) { PhrasePage(lines: phrases) }
                Spacer(minLength: 0)
                Button { sharing = true } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(Theme.Face.text.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityLabel("Share")
            }
        }
    }

    private var menuReadAloud: (() -> Void)? {
        // Each phrase has its own button, in its own language.
        if message.phrases != nil { return nil }
        return { readAloud() }
    }

    /// Whatever the reply says before its first phrase.
    private var phraseNote: String? {
        let first = text.components(separatedBy: "\n\n").first ?? ""
        return first.hasPrefix("**") ? nil : first
    }

    private var sharedAnswer: SharedAnswer {
        let messages = app.current.messages
        let index = messages.firstIndex { $0.id == message.id } ?? 0
        let question = messages[..<index].last { $0.role == .user }?.text
        return SharedAnswer(question: question, answer: text, guide: message.phrases != nil ? "phrase" : isGuidePage ? helper.title : nil)
    }

    private func readAloud() {
        if app.speaker.reading == message.id {
            app.speaker.stop()
        } else {
            app.speaker.read(SpokenReply.lines(of: text), as: message.id)
        }
    }

    private func sourceLine(_ sources: [String]) -> String {
        "\(helper.guide?.title ?? "Written") guide: \(sources.prefix(3).joined(separator: ", "))"
    }
}

/// The passages a reply was written from, as they were written.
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
    var readAloud: (() -> Void)?
    var share: (() -> Void)?
    var select: () -> Void = {}

    var body: some View {
        Button("Copy", systemImage: "doc.on.doc") { Clipboard.copy(text) }
        #if os(iOS)
        Button("Select text", systemImage: "selection.pin.in.out", action: select)
        #endif
        if let share { Button("Share", systemImage: "square.and.arrow.up", action: share) }
        if let readAloud { Button("Read aloud", systemImage: "speaker.wave.2", action: readAloud) }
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

    /// The outline of a held message. The Mac's menus do not lift anything.
    @ViewBuilder
    func liftedShape() -> some View {
        #if os(iOS)
        contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        #else
        self
        #endif
    }

    @ViewBuilder
    func selectSheet(isPresented: Binding<Bool>, text: String) -> some View {
        #if os(iOS)
        sheet(isPresented: isPresented) { SelectTextView(text: text) }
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
