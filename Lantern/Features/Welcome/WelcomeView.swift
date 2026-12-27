import SwiftUI

/// First run, or any time no model is here: one promise, one choice, one
/// download. The lantern fills with light as the model arrives.
struct WelcomeView: View {
    /// Holds the steps and the pages beside them. A plain list of steps dropped
    /// the tap on "How it works".
    @State private var path: NavigationPath

    init(path: [WelcomeStep] = []) { _path = State(initialValue: NavigationPath(path)) }

    var body: some View {
        NavigationStack(path: $path) {
            Hello { path.append(WelcomeStep.pick) }
                .navigationDestination(for: WelcomeStep.self) { step in
                    switch step {
                    case .pick: PickModel { path.append(WelcomeStep.download($0)) }
                    case .download(let entry): Filling(entry: entry)
                    }
                }
                .places()
        }
        .tint(Theme.ink)
    }
}

enum WelcomeStep: Hashable {
    case pick
    case download(ModelEntry)
}

private struct Hello: View {
    @Environment(AppState.self) private var app
    let start: () -> Void
    @State private var lit = false

    var body: some View {
        VStack(spacing: 0) {
            LanternStage(light: lit ? .resting : .unlit)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Light without signal.").titleStyle().accessibilityAddTraits(.isHeader)
                Text(app.guidesOnly
                    ? "First aid, roadside and outdoor guides that live on this \(Platform.product). They work with no internet, and what you ask stays here."
                    : "An AI that lives on this \(Platform.product). It works with no internet, and what you ask stays here.")
                    .font(Theme.Face.text)
                    .lineSpacing(3)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: Theme.Space.s) {
                Button("Get started") { app.guidesOnly ? app.finishWelcome() : start() }.buttonStyle(WideButtonStyle())
                NavigationLink("How it works", value: Place.how)
                    .buttonStyle(.plain)
                    .font(Theme.Face.text.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
            }
            .padding(.top, 36)
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.bottom, Theme.Space.s)
        .readableColumn(520)
        .ground()
        .task {
            // One beat of dark first, so the light is seen coming on.
            try? await Task.sleep(for: .milliseconds(450))
            lit = true
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #else
        .navigationTitle("Lantern")
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        #endif
    }
}

private struct PickModel: View {
    @Environment(AppState.self) private var app
    @State private var chosen: ModelEntry?
    @State private var showAll = false
    let download: (ModelEntry) -> Void

    /// One for words, one for photos, one that thinks harder; whichever of
    /// each this device can run.
    private var short: [ModelEntry] {
        let offered = app.offeredEntries
        let photos = [ModelCatalog.qwen2VL2B, ModelCatalog.smolVLM500M].first { offered.contains($0) }
        return [ModelCatalog.llama3_2_1B, photos, ModelCatalog.llama3_2_3B].compactMap { $0 }.filter { offered.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Pick one to carry.").titleStyle().accessibilityAddTraits(.isHeader)
                Text(summary)
                    .font(Theme.Face.text)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, Theme.Space.s)
                VStack(spacing: 10) {
                    ForEach(showAll ? app.offeredEntries : short) { entry in
                        ModelChoice(entry: entry, verdict: app.verdict(for: entry), selected: chosen == entry) {
                            withAnimation(Theme.Motion.settle) { chosen = entry }
                        }
                    }
                }
                .padding(.top, Theme.Space.xl)
                if !showAll, app.offeredEntries.count > short.count {
                    Button("Show all \(app.offeredEntries.count)") {
                        withAnimation(Theme.Motion.settle) { showAll = true }
                    }
                    .buttonStyle(RowButtonStyle())
                    .font(Theme.Face.text.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
            .padding(.horizontal, Theme.Space.page)
            .readableColumn(520)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { actions }
        .softEdges()
        .ground()
        .sensoryFeedback(.selection, trigger: chosen)
        .onAppear {
            app.refreshDevice()
            if chosen == nil { chosen = short.first { app.verdict(for: $0) == .go } ?? short.first { app.verdict(for: $0).allowsDownload } }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .navigationTitle("Lantern")
        #endif
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let chosen {
                if app.store.installedModel(for: chosen) != nil {
                    Button("Start") {
                        app.select(chosen)
                        app.finishWelcome()
                    }
                    .buttonStyle(WideButtonStyle())
                } else {
                    Button("Download \(chosen.approximateBytes.byteText)") {
                        app.select(chosen)
                        app.store.install(chosen)
                        download(chosen)
                    }
                    .buttonStyle(WideButtonStyle())
                    .disabled(!app.verdict(for: chosen).allowsDownload)
                }
            }
            if app.appleStatus.isAvailable {
                Button("Start with Apple Intelligence") { app.startWithApple() }
                    .buttonStyle(WideButtonStyle(quiet: true))
                Text("Apple's model is already here. No download.")
                    .font(Theme.Face.fine)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.bottom, Theme.Space.s)
        .readableColumn(520)
        .groundedBar()
    }

    private var summary: String {
        let memory = "This \(Platform.product) has \(app.device.memoryAsSold) GB of memory"
        if !app.device.hasAppleGPU { return DeviceCapability.chipReason }
        return switch app.device.tier {
        case .unsupported: "\(memory), which is not enough for the models here."
        case .compact: "\(memory), enough for the small ones. You can add more later."
        case .standard: "\(memory). The small ones fit easily, larger ones are tight. You can add more later."
        case .pro: "\(memory), enough for any of these. You can add more later."
        }
    }
}

private struct ModelChoice: View {
    let entry: ModelEntry
    let verdict: Verdict
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        Button(action: choose) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.job).font(Theme.Face.step.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(entry.jobSummary).font(Theme.Face.note).foregroundStyle(Theme.muted)
                    HStack(spacing: Theme.Space.m) {
                        Text(entry.approximateBytes.byteText).fontWeight(.medium).foregroundStyle(Theme.ink)
                        Text(verdict.words).foregroundStyle(verdict.allowsDownload ? Theme.muted : Theme.danger)
                    }
                    .font(Theme.Face.note)
                    .padding(.top, 6)
                    if selected, let reason = verdict.reason {
                        Text(reason).font(Theme.Face.fine).foregroundStyle(Theme.muted).padding(.top, 2)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Circle().strokeBorder(Theme.hairline, lineWidth: 1.5)
                    if selected {
                        Circle().fill(Theme.accent)
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Theme.onAccent)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, Theme.Space.l)
            .background(Theme.surface, in: shape)
            .overlay(shape.strokeBorder(Theme.ink, lineWidth: 2).opacity(selected ? 1 : 0))
        }
        .buttonStyle(RowButtonStyle())
        .disabled(!verdict.allowsDownload)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The download, as light rising in the glass.
private struct Filling: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let entry: ModelEntry

    var body: some View {
        let status = app.store.status(for: entry)
        let part = app.downloadPart(of: entry) ?? 0
        let ready = app.store.installedModel(for: entry) != nil
        VStack(spacing: 0) {
            LanternStage(light: ready ? .resting : .filling(part))
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if ready {
                    Text("Your light is on.").titleStyle().accessibilityAddTraits(.isHeader)
                    Text("Lantern can answer without the internet now. Try it in airplane mode.")
                        .font(Theme.Face.text).lineSpacing(3).foregroundStyle(Theme.muted)
                } else if case .failed(let why) = status {
                    Text("The download stopped.").titleStyle().accessibilityAddTraits(.isHeader)
                    Text(why).font(Theme.Face.text).foregroundStyle(Theme.muted)
                } else {
                    BigReading(value: "\(Int((part * 100).rounded()))", unit: "%")
                    DownloadProgress(entry: entry)
                    Text("After this, Lantern answers without the internet. Keep it open until the light is full.")
                        .font(Theme.Face.text).lineSpacing(3).foregroundStyle(Theme.muted)
                        .padding(.top, Theme.Space.s)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if ready {
                    Button("Start") { app.finishWelcome() }.buttonStyle(WideButtonStyle())
                } else if case .failed = status {
                    Button("Try again") { app.store.install(entry) }.buttonStyle(WideButtonStyle())
                } else {
                    Button("Cancel") {
                        app.store.cancel(entry)
                        dismiss()
                    }
                    .buttonStyle(WideButtonStyle(quiet: true))
                }
            }
            .padding(.top, Theme.Space.xl)
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.bottom, Theme.Space.s)
        .readableColumn(520)
        .animation(Theme.Motion.settle, value: ready)
        .ground()
        .sensoryFeedback(.success, trigger: ready) { _, now in now }
        .navigationBarBackButtonHidden()
        #if os(iOS)
        // A phone that sleeps pauses the download.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }
}
