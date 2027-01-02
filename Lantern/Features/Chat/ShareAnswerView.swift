import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// What a shared answer says about itself, on the card and in plain text.
nonisolated struct SharedAnswer: Equatable {
    var question: String?
    let answer: String
    /// The guide a reply was copied from, such as "Roadside".
    let guide: String?
    /// The app's own words, with no model involved.
    var isFixed = false

    /// Longer than this and a card is a scroll, not a card.
    static let longestCard = 1_800

    var fitsCard: Bool { answer.count <= Self.longestCard }

    /// True, and the reason to pass it on.
    var origin: String {
        if isFixed { return "Written into the app, not by AI." }
        return guide.map { "From the \($0.lowercased()) guide in Lantern." }
            ?? "Written by AI on \(Platform.product == "iPad" ? "an iPad" : Platform.product == "Mac" ? "a Mac" : "an iPhone"), with no internet."
    }

    var text: String {
        let plain = String(MarkdownLite.attributed(answer).characters).trimmingCharacters(in: .whitespacesAndNewlines)
        return [question.map { "“\($0)”" }, plain, "Lantern. \(origin)"].compactMap(\.self).joined(separator: "\n\n")
    }
}

/// The card as a picture file, for any app that takes one.
nonisolated struct SharedCard: Transferable {
    let png: Data
    let picture: CGImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName("Lantern.png")
    }
}

/// See exactly what will be sent, choose card or text, then share.
struct ShareAnswerView: View {
    let answer: SharedAnswer
    @State private var asText = false
    @State private var showsQuestion = true
    @State private var card: SharedCard?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    private var shown: SharedAnswer {
        var shown = answer
        if !showsQuestion { shown.question = nil }
        return shown
    }

    private var isText: Bool { asText || !answer.fitsCard }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if isText {
                        Text(shown.text)
                            .font(Theme.Face.text)
                            .lineSpacing(4)
                            .foregroundStyle(Theme.ink)
                            .padding(Theme.Space.page)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        AnswerCard(answer: shown)
                    }
                }
                .background(Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
                .frame(maxWidth: AnswerCard.width)
                .frame(maxWidth: .infinity)
                .padding(Theme.Space.page)
            }
            .background(Theme.surface.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { controls }
            .navigationTitle("Share")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .tint(Theme.ink)
        .task(id: shown) { if answer.fitsCard { card = AnswerCard.picture(of: shown, scheme: scheme) } }
        #if os(macOS)
        .frame(width: 480, height: 640)
        #endif
    }

    private var controls: some View {
        VStack(spacing: Theme.Space.m) {
            if answer.fitsCard {
                Picker("Share as", selection: $asText) {
                    Text("Card").tag(false)
                    Text("Text").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if answer.question != nil {
                Toggle("Include my question", isOn: $showsQuestion)
                    .font(Theme.Face.text)
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.flame)
            }
            if isText {
                ShareLink(item: shown.text) { Text("Share") }.buttonStyle(WideButtonStyle())
            } else if let card {
                ShareLink(item: card, preview: SharePreview("From Lantern", image: Image(decorative: card.picture, scale: 3))) { Text("Share") }
                    .buttonStyle(WideButtonStyle())
            }
        }
        .padding(Theme.Space.page)
        .background(Theme.background)
    }
}

/// The answer in Lantern's own look, light or dark to match the phone it came
/// from, with the lantern still lit at the foot of it.
struct AnswerCard: View {
    let answer: SharedAnswer
    static let width: CGFloat = 390

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            if let question = answer.question {
                Text(question)
                    .font(Theme.Face.text)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ReplyText(text: answer.answer)
            HStack(spacing: Theme.Space.m) {
                // The picture is square with room around the glass: keep the
                // glass, and let its glow fade out instead of being cut.
                Image(.lanternBright)
                    .resizable()
                    .frame(width: 92, height: 92)
                    .mask { Capsule().frame(width: 34, height: 66).offset(y: -2).blur(radius: 1.5) }
                    .frame(width: 34, height: 66)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lantern")
                        .font(Theme.Face.step.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(answer.origin)
                        .font(Theme.Face.note)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, Theme.Space.s)
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background)
        // Cards look the same whoever sends them.
        .dynamicTypeSize(.large)
    }

    static func picture(of answer: SharedAnswer, scheme: ColorScheme) -> SharedCard? {
        let renderer = ImageRenderer(content: AnswerCard(answer: answer).frame(width: width).environment(\.colorScheme, scheme))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, nil)
        return CGImageDestinationFinalize(file) ? SharedCard(png: data as Data, picture: image) : nil
    }
}
