import SwiftUI

/// "This iPhone": what the device is doing for you, then the models on it.
struct DeviceView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SpeedSection(speed: app.live?.tokensPerSecond ?? app.lastStats?.tokensPerSecond,
                             writing: app.isGenerating,
                             trace: app.speedTrace)
                DeviceReadings()
                    .padding(.horizontal, Theme.Space.page)
                    .padding(.top, Theme.Space.l)
                ModelsList()
                    .padding(.horizontal, Theme.Space.page)
                    .padding(.top, Theme.Space.l)
                DeviceDetails()
                    .padding(.horizontal, Theme.Space.page)
                    .padding(.top, Theme.Space.xl)
            }
            .padding(.top, Theme.Space.s)
            .padding(.bottom, Theme.Space.xl)
            .readableColumn()
        }
        .softEdges()
        .ground()
        .navigationTitle("This \(Platform.product)")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: Place.settings) { Label("Settings", systemImage: "gearshape") }
            }
        }
        #endif
        .onAppear { app.refreshDevice() }
    }
}

private struct SpeedSection: View {
    let speed: Double?
    let writing: Bool
    let trace: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(writing ? "Writing now" : "Writing speed, last reply")
                    .font(Theme.Face.note)
                    .foregroundStyle(Theme.muted)
                if let speed, speed > 0 {
                    BigReading(value: "\(Int(speed.rounded()))", unit: "tokens a second")
                } else {
                    Text("Ask something and it shows here.")
                        .font(Theme.Face.lead.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, Theme.Space.s)
                }
            }
            .padding(.horizontal, Theme.Space.page)
            if trace.count > 1 {
                SpeedCurve(values: trace)
                    .frame(height: 116)
                    .padding(.top, Theme.Space.s)
            }
        }
    }
}

/// Memory, heat, and what never happened. Read once a second while on screen.
private struct DeviceReadings: View {
    @Environment(AppState.self) private var app
    @State private var memory: MemorySnapshot?

    var body: some View {
        VStack(spacing: 0) {
            ReadingPair {
                let used = (memory?.mlxActive ?? 0).byteParts
                Reading(label: "Model memory", value: used.number, unit: "\(used.unit) of \(app.device.availableMemory.byteText)")
                Reading(label: "Temperature", value: Heat.name(memory?.thermalState ?? app.device.thermalState))
            }
            ReadingPair {
                Reading(label: "Sent to a server", value: "Nothing")
                Reading(label: "Water saved, estimate", value: Impact.waterParts(app.impact.waterSavedMillilitres).number, unit: Impact.waterParts(app.impact.waterSavedMillilitres).unit)
            }
        }
        .task {
            // The simulator and older chips have no MLX to ask.
            if app.isPreview || app.device.isSimulator || !app.device.hasAppleGPU {
                memory = app.live?.memory
                return
            }
            while !Task.isCancelled {
                // MLX's counters take the allocator lock; never wait on the main thread.
                memory = await Task.detached(priority: .utility) { InferenceEngine.memorySnapshot() }.value
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// The four steps the system reports, in words. It does not give apps degrees.
nonisolated enum Heat {
    static func name(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Very hot"
        default: "Cool"
        }
    }

    static func sentence(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .fair: "Warming up, which is normal while replies are written."
        case .serious: "Hot enough that the system is slowing things to cool down; replies will come more slowly."
        case .critical: "Very hot. The system is slowing everything hard. Give it a minute before the next long reply."
        default: "Running cool."
        }
    }
}

/// The numbers under the numbers, for anyone who wants them.
private struct DeviceDetails: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            DisclosureGroup {
                VStack(spacing: Theme.Space.m) {
                    line("Hardware", app.device.hardwareModel)
                    line("Chip", app.device.gpuName.replacingOccurrences(of: " GPU", with: ""))
                    line("Graphics family", app.device.gpuFamily)
                    line("Memory", app.device.physicalMemory.byteText)
                    line("Lantern may use now", app.device.availableMemory.byteText)
                    line("Free storage", app.device.freeDisk.byteText)
                    line("Models on disk", app.store.bytesOnDisk.byteText)
                    line("Size class", "\(app.device.tier)")
                    line("Engine", engine)
                    if let context = app.context {
                        line("Chat so far", "\(context.tokens) of \(context.limit) tokens")
                    }
                }
                .padding(.vertical, Theme.Space.m)
            } label: {
                Text("Hardware details").font(Theme.Face.text.weight(.medium)).foregroundStyle(Theme.ink)
            }
            .tint(Theme.muted)
            .padding(.vertical, Theme.Space.m)
            Hairline()
            NavigationLink(value: Place.speedTest) {
                HStack {
                    Text("Speed test").font(Theme.Face.text.weight(.medium)).foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "chevron.right").font(Theme.Face.fine.weight(.semibold)).foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 14)
            }
            .buttonStyle(RowButtonStyle())
            Hairline()
        }
    }

    private var engine: String {
        switch app.engineState {
        case .empty: "not loaded"
        case .loading: "loading"
        case .ready: "ready"
        case .generating: "writing"
        }
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.muted)
            Spacer(minLength: Theme.Space.l)
            Text(value).monospacedDigit().foregroundStyle(Theme.ink).multilineTextAlignment(.trailing)
        }
        .font(Theme.Face.note)
        .accessibilityElement(children: .combine)
    }
}
