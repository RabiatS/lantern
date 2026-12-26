import SwiftUI

/// Run the model like an instrument, and see what the app has noticed about itself.
struct SpeedTestView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Form {
            Section {
                if let progress = app.benchmarkProgress {
                    HStack {
                        ProgressView()
                        Text(progress)
                        Spacer()
                        Button("Stop") { app.stopBenchmark() }.buttonStyle(SmallButtonStyle())
                    }
                } else {
                    row("Quick", "Five short prompts from cold") { app.runBenchmark(.quick) }
                    row("Two minutes", "Keeps writing, to see how heat slows it") { app.runBenchmark(.sustained(minutes: 2)) }
                }
            } footer: {
                Text("Tests whichever is answering now. Run it once with Lantern and once with Apple Intelligence to compare them. Results are saved to \(Platform.filesPlace), under Benchmarks.")
            }
            if let report = app.lastBenchmark { ReportSection(report: report) }
            if !app.benchmarks.isEmpty { ComparisonSection() }
            Section {
                LabeledContent("Pauses noticed", value: "\(app.hangs.count)")
                if app.hangs.count > 0 {
                    LabeledContent("Longest", value: "\(app.hangs.longestMilliseconds) ms")
                }
                LabeledContent("Memory warnings", value: "\(app.pressure.warningCount)")
            } header: {
                Text("Since Lantern opened")
            } footer: {
                Text("A pause is the screen standing still for more than a quarter of a second. Each is written to \(Platform.filesPlace), under Diagnostics.")
            }
        }
        .formStyle(.grouped)
        .groupedPage("Speed test")
    }

    private func row(_ title: String, _ detail: String, run: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(Theme.Face.note).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button("Run", action: run)
                .buttonStyle(SmallButtonStyle())
                .disabled(app.isBusy || !app.readyForOffline)
        }
    }
}

private struct ReportSection: View {
    let report: BenchmarkReport

    var body: some View {
        Section("Last test") {
            Text(report.note).font(Theme.Face.note).foregroundStyle(Theme.muted)
            if let first = report.samples.first {
                LabeledContent("First word after", value: String(format: "%.2f s", first.timeToFirstToken))
                LabeledContent("Tokens a second", value: String(format: "%.0f", first.tokensPerSecond))
                LabeledContent("Most memory used", value: first.mlxPeakBytes.byteText)
            }
            if let last = report.sustained.last {
                LabeledContent("At the end", value: String(format: "%.0f tokens a second", last.tokensPerSecond))
            }
        }
    }
}

private struct ComparisonSection: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Section {
            Grid(alignment: .leading, horizontalSpacing: Theme.Space.l, verticalSpacing: Theme.Space.m) {
                GridRow {
                    Text("")
                    Text("Lantern").fontWeight(.semibold)
                    Text("Apple").fontWeight(.semibold)
                }
                row("First word") { String(format: "%.2f s", $0.timeToFirstToken) }
                row("Tokens a second") { String(format: "%.0f", $0.tokensPerSecond) }
                row("Memory in app") { $0.mlxPeakBytes.byteText }
            }
            .font(Theme.Face.note)
            .monospacedDigit()
        } header: {
            Text("Side by side")
        } footer: {
            Text("Apple's token figures are estimated from characters, because the system does not report them. Its memory is held by the system, not by Lantern.")
        }
    }

    private func row(_ label: String, _ value: @escaping (BenchmarkSample) -> String) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.muted)
            Text(app.benchmarks[.lantern]?.samples.first.map(value) ?? "Not run")
            Text(app.benchmarks[.apple]?.samples.first.map(value) ?? "Not run")
        }
    }
}

extension View {
    /// A native grouped list on Lantern's ground, with its cards.
    func groupedPage(_ title: String) -> some View {
        scrollContentBackground(.hidden)
            .ground()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
    }
}
