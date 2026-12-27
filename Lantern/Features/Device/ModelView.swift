import SwiftUI

/// One model: whether it fits here, how big it is, and the one thing to do.
struct ModelView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    let entry: ModelEntry

    var body: some View {
        let verdict = app.verdict(for: entry)
        let status = app.store.status(for: entry)
        let isCustom = app.customModels.contains(entry)
        ModelPage(
            title: entry.job,
            summary: entry.jobSummary + ".",
            verdict: verdict,
            readings: [
                ("Download", entry.approximateBytes.byteParts.number, entry.approximateBytes.byteParts.unit),
                ("Size", String(format: "%.1f", entry.parameterBillions), "billion"),
            ],
            facts: [
                ("Name", entry.displayName),
                ("Family", entry.family),
                ("Published as", entry.id),
                ("Memory at full stretch", DeviceCapability.estimatedPeakBytes(for: entry, tier: app.device.tier).byteText),
            ]
        ) {
            switch status {
            case .installed:
                if app.selectedEntry == entry, !app.usingApple {
                    Label("In use", systemImage: "checkmark")
                        .font(Theme.Face.text.weight(.semibold))
                        .foregroundStyle(Theme.flameText)
                        .frame(maxWidth: .infinity, minHeight: 52)
                } else {
                    Button("Use this model") {
                        app.select(entry)
                        if app.usingApple { app.backend = .lantern }
                    }
                    .buttonStyle(WideButtonStyle())
                }
                Button("Delete from this \(Platform.product)") { confirmDelete = true }
                    .buttonStyle(DangerTextStyle())
            case .notInstalled, .failed:
                if case .failed(let why) = status {
                    Text(why).font(Theme.Face.note).foregroundStyle(Theme.danger)
                }
                Button("Download \(entry.approximateBytes.byteText)") { app.store.install(entry) }
                    .buttonStyle(WideButtonStyle())
                    .disabled(!verdict.allowsDownload)
                if isCustom {
                    Button("Take off my list") {
                        app.removeCustomModel(entry)
                        dismiss()
                    }
                    .buttonStyle(DangerTextStyle())
                }
            default:
                DownloadProgress(entry: entry)
                Button("Cancel") { app.store.cancel(entry) }.buttonStyle(WideButtonStyle(quiet: true))
            }
        }
        .confirmationDialog("Delete \(entry.displayName)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { app.removeModel(entry) }
        } message: {
            Text("Frees \(entry.approximateBytes.byteText). You can download it again any time on Wi-Fi.")
        }
    }
}

/// The picture maker, on the same page as the others.
struct PictureModelView: View {
    @Environment(AppState.self) private var app
    @State private var confirmDelete = false

    var body: some View {
        let verdict = PictureModel.verdict(report: app.device)
        ModelPage(
            title: "Draws pictures",
            summary: "Turns a description into a small picture. Type it, then choose Draw a picture from the plus button. It is the heaviest thing in the app, so the words model steps aside while it works.",
            verdict: verdict,
            readings: [
                ("Download", PictureModel.totalBytes.byteParts.number, PictureModel.totalBytes.byteParts.unit),
                ("Picture", "512", "by 512"),
            ],
            facts: [("Name", PictureModel.displayName), ("Published as", PictureModel.repo)]
        ) {
            switch app.pictures.status {
            case .installed:
                Button("Delete from this \(Platform.product)") { confirmDelete = true }.buttonStyle(DangerTextStyle())
            case .notInstalled, .failed:
                if case .failed(let why) = app.pictures.status {
                    Text(why).font(Theme.Face.note).foregroundStyle(Theme.danger)
                }
                Button("Download \(PictureModel.totalBytes.byteText)") { app.getPictureModel() }
                    .buttonStyle(WideButtonStyle())
                    .disabled(!verdict.allowsDownload)
            default:
                FillBar(part: app.pictures.part)
                Button("Cancel") { app.pictures.cancel() }.buttonStyle(WideButtonStyle(quiet: true))
            }
        }
        .confirmationDialog("Delete the picture model?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { try? app.pictures.remove() }
        } message: {
            Text("Frees \(PictureModel.totalBytes.byteText).")
        }
    }
}

private struct ModelPage<Actions: View>: View {
    let title: String
    let summary: String
    let verdict: Verdict
    let readings: [(label: String, value: String, unit: String)]
    let facts: [(label: String, value: String)]
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).titleStyle().accessibilityAddTraits(.isHeader)
                Text(summary).font(Theme.Face.text).foregroundStyle(Theme.muted).padding(.top, Theme.Space.xs)
                FitWords(verdict: verdict).padding(.vertical, Theme.Space.xl)
                ReadingPair {
                    ForEach(readings, id: \.label) { Reading(label: $0.label, value: $0.value, unit: $0.unit) }
                }
                Hairline()
                ForEach(facts, id: \.label) { fact in
                    HStack(alignment: .firstTextBaseline) {
                        Text(fact.label).foregroundStyle(Theme.muted)
                        Spacer(minLength: Theme.Space.l)
                        Text(fact.value).foregroundStyle(Theme.ink).multilineTextAlignment(.trailing)
                    }
                    .font(Theme.Face.note)
                    .padding(.top, Theme.Space.m)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.vertical, Theme.Space.s)
            .readableColumn()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Theme.Space.s) { actions }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.s)
                .readableColumn()
                .groundedBar()
        }
        .ground()
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .navigationTitle(title)
        #endif
    }
}

/// The green light, in words big enough to be the answer.
struct FitWords: View {
    let verdict: Verdict

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verdict.words)
                .font(Theme.Face.reading.weight(.semibold))
                .tracking(-0.7)
                .foregroundStyle(verdict.allowsDownload ? Theme.ink : Theme.danger)
            Text(verdict.reason ?? "It will run well on this \(Platform.product).")
                .font(Theme.Face.text)
                .foregroundStyle(Theme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Red words, no box. For deleting things.
struct DangerTextStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Face.text.weight(.medium))
            .foregroundStyle(isEnabled ? Theme.danger : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

struct FillBar: View {
    let part: Double

    var body: some View {
        GeometryReader { room in
            Capsule().fill(Theme.fill)
                .overlay(alignment: .leading) {
                    Capsule().fill(Theme.flame).frame(width: max(6, room.size.width * min(1, part)))
                }
        }
        .frame(height: 6)
        .animation(.linear(duration: 0.3), value: part)
        .accessibilityElement()
        .accessibilityLabel("Download")
        .accessibilityValue("\(Int(part * 100)) percent")
    }
}

/// The bar, what it is doing, and how much is in.
struct DownloadProgress: View {
    @Environment(AppState.self) private var app
    let entry: ModelEntry

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            FillBar(part: app.downloadPart(of: entry) ?? 0)
            HStack {
                Text(words)
                Spacer()
                if case .downloading(let written, let total, _) = app.store.status(for: entry) {
                    Text("\(written.byteText) of \(total.byteText)").monospacedDigit()
                }
            }
            .font(Theme.Face.note)
            .foregroundStyle(Theme.muted)
        }
    }

    private var words: String {
        switch app.store.status(for: entry) {
        case .fetchingManifest: "Checking the files"
        case .waitingForNetwork: "Waiting for Wi-Fi. It starts by itself."
        case .verifying: "Checking the download"
        default: entry.job
        }
    }
}
