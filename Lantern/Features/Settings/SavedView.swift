import SwiftUI

/// What staying on this device has saved, with the lantern at its shoulder.
struct SavedView: View {
    @Environment(AppState.self) private var app
    @ScaledMetric(relativeTo: .largeTitle) private var size = 96.0

    var body: some View {
        let water = Impact.waterParts(app.impact.waterSavedMillilitres)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(app.impact.replies)")
                        .font(.system(size: size, weight: .medium))
                        .tracking(-5)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .padding(.leading, -5)
                        .foregroundStyle(Theme.ink)
                    Text(app.impact.replies == 1 ? "reply that never left this \(Platform.product)" : "replies that never left this \(Platform.product)")
                        .font(Theme.Face.lead.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: 230, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .padding(.top, 170)
                .padding(.bottom, Theme.Space.xl)
                Reading(label: "Water saved, estimate", value: water.number, unit: water.unit + glasses)
                Reading(label: "Energy saved, estimate", value: String(format: "%.1f", app.impact.wattHoursSaved), unit: "Wh" + charges)
                Reading(label: "Words kept here", value: (app.impact.charactersKeptOnPhone / 5).formatted())
                Hairline()
                Text("Replies and words are counted. Water and energy are estimates, set against a typical data center reply.")
                    .font(Theme.Face.note)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, Theme.Space.l)
                NavigationLink(value: Place.how) {
                    HStack(spacing: 6) {
                        Text("How this is worked out")
                        Image(systemName: "chevron.right").font(Theme.Face.fine.weight(.bold))
                    }
                    .font(Theme.Face.text.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
                }
                .buttonStyle(RowButtonStyle())
            }
            .padding(.horizontal, Theme.Space.page)
            .readableColumn()
            .background(alignment: .topTrailing) {
                LanternGlass(light: .resting)
                    .frame(width: 440, height: 440)
                    .offset(x: 190, y: -20)
                    .accessibilityHidden(true)
            }
        }
        .ground()
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .navigationTitle("What you have saved")
        #endif
    }

    private var glasses: String {
        let count = app.impact.glassesOfWaterSaved
        return count >= 0.1 ? String(format: ", about %.1f glasses", count) : ""
    }

    private var charges: String {
        let count = app.impact.phoneChargesSaved
        return count >= 1 ? ", about \(Int(count.rounded())) phone charge\(Int(count.rounded()) == 1 ? "" : "s")" : ""
    }
}
