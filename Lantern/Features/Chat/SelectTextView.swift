#if os(iOS)
import SwiftUI
import UIKit

/// One message on its own page, with the system's own selection handles, for
/// copying just a part. Not done in the chat itself: selectable text there
/// made scrolling stutter, and SwiftUI's only selects the whole message.
struct SelectTextView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let plain = String(MarkdownLite.attributed(text).characters)
        NavigationStack {
            SelectableText(text: plain)
                .readableColumn()
                .ground()
                .navigationTitle("Select text")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Copy all") {
                            Clipboard.copy(plain)
                            dismiss()
                        }
                    }
                }
        }
        .tint(Theme.ink)
        .presentationDetents([.medium, .large])
    }
}

private struct SelectableText: UIViewRepresentable {
    let text: String

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: Theme.Space.m, left: Theme.Space.page - 5, bottom: Theme.Space.xl, right: Theme.Space.page - 5)
        view.tintColor = UIColor(Theme.flame)
        view.alwaysBounceVertical = true
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        guard view.text != text else { return }
        let lines = NSMutableParagraphStyle()
        lines.lineSpacing = 5
        view.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body),
            .foregroundColor: UIColor(Theme.ink),
            .paragraphStyle: lines,
        ])
    }
}
#endif
