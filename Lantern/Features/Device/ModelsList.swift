import SwiftUI

/// Every model, by what it is good for. The one in use has a check; the rest
/// are a tap from being used or fetched. The row itself opens the details.
struct ModelsList: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Models")
                .font(Theme.Face.step.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.bottom, Theme.Space.m)
                .accessibilityAddTraits(.isHeader)
            ForEach(ModelCatalog.builtIn + app.customModels) { ModelRow(entry: $0) }
            PictureModelRow()
            if app.showsAdvanced {
                NavigationLink(value: Place.addModel) {
                    ModelRowBody(title: "Add a model", detail: "From Hugging Face, by name") {
                        Image(systemName: "plus").font(Theme.Face.text.weight(.semibold)).foregroundStyle(Theme.muted).frame(width: 44, height: 44)
                    }
                }
                .buttonStyle(RowButtonStyle())
            }
        }
    }
}

private struct ModelRow: View {
    @Environment(AppState.self) private var app
    let entry: ModelEntry

    var body: some View {
        let verdict = app.verdict(for: entry)
        HStack(spacing: 0) {
            NavigationLink(value: Place.model(entry)) {
                ModelRowBody(title: entry.job, detail: detail(verdict)) { EmptyView() }
            }
            .buttonStyle(RowButtonStyle())
            ModelRowControl(entry: entry, verdict: verdict)
                .frame(maxHeight: .infinity, alignment: .center)
                .overlay(alignment: .top) { Hairline() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func detail(_ verdict: Verdict) -> String {
        let name = entry.job == entry.displayName ? "Added by you" : entry.displayName
        let base = "\(name), \(entry.approximateBytes.byteText)"
        return verdict == .go ? base : "\(base). \(verdict.words)"
    }
}

/// Title and one quiet line, under a hairline, with room for a control.
struct ModelRowBody<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Theme.Face.text.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(detail).font(Theme.Face.note).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .frame(minHeight: 62)
        }
    }
}

/// Check, Use, Get, or how far along it is.
struct ModelRowControl: View {
    @Environment(AppState.self) private var app
    let entry: ModelEntry
    let verdict: Verdict

    var body: some View {
        switch app.store.status(for: entry) {
        case .installed:
            if app.selectedEntry == entry, !app.usingApple {
                Image(systemName: "checkmark")
                    .font(Theme.Face.text.weight(.bold))
                    .foregroundStyle(Theme.flame)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("In use")
            } else {
                Button("Use") {
                    app.select(entry)
                    if app.usingApple { app.backend = .lantern }
                }
                .buttonStyle(SmallButtonStyle())
            }
        case .notInstalled, .failed:
            Button("Get") { app.store.install(entry) }
                .buttonStyle(SmallButtonStyle())
                .disabled(!verdict.allowsDownload)
        default:
            FillRing(part: app.downloadPart(of: entry) ?? 0) { app.store.cancel(entry) }
        }
    }
}

/// How much has arrived, around the button that stops it.
struct FillRing: View {
    let part: Double
    let cancel: () -> Void

    var body: some View {
        Button(action: cancel) {
            ZStack {
                Circle().stroke(Theme.fill, lineWidth: 3)
                Circle().trim(from: 0, to: max(0.02, part))
                    .stroke(Theme.flame, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.3), value: part)
                Image(systemName: "stop.fill").font(.system(size: 9)).foregroundStyle(Theme.ink)
            }
            .frame(width: 28, height: 28)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cancel download")
        .accessibilityValue("\(Int(part * 100)) percent")
    }
}

private struct PictureModelRow: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let verdict = PictureModel.verdict(report: app.device)
        HStack(spacing: 0) {
            NavigationLink(value: Place.pictures) {
                ModelRowBody(title: "Draws pictures", detail: detail(verdict)) { EmptyView() }
            }
            .buttonStyle(RowButtonStyle())
            control(verdict)
                .frame(maxHeight: .infinity, alignment: .center)
                .overlay(alignment: .top) { Hairline() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func detail(_ verdict: Verdict) -> String {
        let base = "\(PictureModel.displayName), \(PictureModel.totalBytes.byteText)"
        return verdict == .go ? base : "\(base). \(verdict.words)"
    }

    @ViewBuilder
    private func control(_ verdict: Verdict) -> some View {
        switch app.pictures.status {
        case .installed:
            Image(systemName: "checkmark").font(Theme.Face.text.weight(.bold)).foregroundStyle(Theme.muted)
                .frame(width: 44, height: 44).accessibilityLabel("Downloaded")
        case .notInstalled, .failed:
            Button("Get") { app.getPictureModel() }
                .buttonStyle(SmallButtonStyle())
                .disabled(!verdict.allowsDownload)
        default:
            FillRing(part: app.pictures.part) { app.pictures.cancel() }
        }
    }
}
