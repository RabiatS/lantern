#if os(macOS)
import SwiftUI

/// The Mac's side panel: what the machine is doing, in the same numbers the
/// phone shows, plus the ones only a Mac gives up. Hover any of them for a
/// sentence about what it means.
struct MacReadings: View {
    let metrics: MacMetrics
    let speed: Double?
    let trace: [Double]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("This Mac").font(Theme.Face.head).foregroundStyle(Theme.ink)
                    .padding(.bottom, Theme.Space.m)
                if let speed, speed > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(Int(speed.rounded()))")
                            .font(.system(size: 44, weight: .medium)).tracking(-1.6).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("tokens a second").font(Theme.Face.small).foregroundStyle(Theme.muted)
                    }
                    .lineLimit(1)
                    .help("How many word pieces the model writes each second. A token is about three quarters of a word.")
                    if trace.count > 1 {
                        SpeedCurve(values: trace).frame(height: 76).padding(.vertical, Theme.Space.s)
                    }
                }
                if let sample = metrics.latest {
                    MacSampleRows(sample: sample)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text("Read once a second from what macOS reports to apps. Nothing is stored or sent.")
                    .font(Theme.Face.small)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, Theme.Space.s)
            }
            .padding(Theme.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .ground()
    }
}

private struct MacSampleRows: View {
    let sample: MacSample

    var body: some View {
        VStack(spacing: 0) {
            Reading(label: "Graphics chip", value: sample.gpuBusy.map(Self.percent) ?? "Not reported", unit: sample.gpuBusy == nil ? "" : "%")
                .help("Where the model does its arithmetic. It jumps while a reply is written and settles after.")
            Reading(label: "Processor", value: sample.cpuBusy.map(Self.percent) ?? "Measuring", unit: sample.cpuBusy == nil ? "" : "%")
                .help("Every app on this Mac together. The graphics chip runs the model, not the processor.")
            Reading(label: "Lantern's memory", value: sample.appMemory.byteParts.number, unit: sample.appMemory.byteParts.unit)
                .help("The model is \(sample.modelMemory.byteText) of it. The whole Mac is using \(sample.systemUsed.byteText) of \(sample.systemTotal.byteText).")
            Reading(label: "Temperature", value: Heat.name(sample.thermal))
                .help(Heat.sentence(sample.thermal) + " macOS reports heat in four steps, not degrees.")
            if let battery = sample.battery {
                Reading(label: battery.charging ? "Battery, charging" : "Battery", value: Self.percent(battery.level), unit: "%")
                    .help(sample.lowPower
                          ? "Low Power Mode is on, so macOS holds the chip back and replies come more slowly."
                          : "Replies draw more power while they are written. A long session on battery will use some charge.")
            }
            Reading(label: "Sent to a server", value: "Nothing")
                .help("Lantern only goes online to download a model you ask for.")
        }
    }

    private static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))" }
}
#endif
