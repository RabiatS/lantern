import SwiftUI

/// "What do you need?" Every helper, the ones for bad moments first.
struct HelpersView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    let pick: (Persona) -> Void

    private static let order: [Persona] = [
        .firstAid, .roadside, .outdoors, .travel, .tutor, .curious, .dayOut, .calm, .fieldNotes, .electronicsTutor, .general,
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("What do you need?").titleStyle()
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, Theme.Space.l)
                    ForEach(app.guidesOnly ? Persona.withoutModel : Self.order, id: \.self) { persona in
                        Button {
                            pick(persona)
                            dismiss()
                        } label: {
                            HelperRow(persona: persona)
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
                .padding(.horizontal, Theme.Space.page)
                .padding(.bottom, Theme.Space.xl)
                .readableColumn()
            }
            .softEdges()
            .ground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .tint(Theme.ink)
        #if os(macOS)
        .frame(width: 520, height: 640)
        #endif
    }
}

private struct HelperRow: View {
    let persona: Persona

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: Theme.Space.l) {
                Image(systemName: persona.symbol)
                    .font(Theme.Face.step)
                    .foregroundStyle(Theme.flame)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(persona.title).font(Theme.Face.text.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(persona.summary).font(Theme.Face.note).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if persona.guide != nil {
                    Label("Guide", systemImage: "book.closed")
                        .font(Theme.Face.fine)
                        .foregroundStyle(Theme.muted)
                        .accessibilityLabel("Answers from a written guide")
                }
            }
            .frame(minHeight: 62)
        }
        .accessibilityElement(children: .combine)
    }
}
