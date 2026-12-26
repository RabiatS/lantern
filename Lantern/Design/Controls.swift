import SwiftUI

/// The full-width button. Ink for the one thing to do, quiet for the other.
struct WideButtonStyle: ButtonStyle {
    var quiet = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Face.text.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(quiet ? Theme.ink : Theme.onAccent)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.s)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(quiet ? Theme.fill : Theme.accent, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .pressFeedback(configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// The small one at the end of a row: Get, Use, Cancel.
struct SmallButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Face.note.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 32)
            .background(Theme.fill, in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .pressFeedback(configuration.isPressed)
            // Thirty-two points to look at, forty-four to touch.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// A row or a tile: dims under the finger, no other decoration.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.25), value: configuration.isPressed)
    }
}

private extension View {
    /// Down at once, back up gently.
    func pressFeedback(_ pressed: Bool) -> some View {
        scaleEffect(pressed ? 0.97 : 1)
            .opacity(pressed ? 0.85 : 1)
            .animation(pressed ? .easeOut(duration: 0.08) : Theme.Motion.settle, value: pressed)
    }
}

/// Starts and stops a voice. Orange while it speaks, like everything live.
struct ReadAloudButton: View {
    let isReading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isReading ? "stop.fill" : "speaker.wave.2")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 24)
                Text(isReading ? "Stop" : "Read aloud")
            }
            .font(Theme.Face.text.weight(.medium))
            .foregroundStyle(isReading ? Theme.flameText : Theme.ink)
            .frame(minHeight: 44)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityLabel(isReading ? "Stop reading" : "Read aloud")
    }
}

/// The thin line above a row.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.75).accessibilityHidden(true)
    }
}

/// A label, a number and its unit, under a thin line.
struct Reading: View {
    let label: String
    let value: String
    var unit = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Hairline().padding(.bottom, Theme.Space.s)
            Text(label)
                .font(Theme.Face.note)
                .foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(Theme.Face.reading.weight(.medium))
                    .tracking(-0.8)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(Theme.ink)
                if !unit.isEmpty {
                    Text(unit)
                        .font(Theme.Face.small)
                        .foregroundStyle(Theme.muted)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .padding(.bottom, Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Two readings side by side, or one under the other when the text is large.
struct ReadingPair<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.page))
        layout { content }
    }
}

/// The one enormous number on a screen.
struct BigReading: View {
    let value: String
    var unit = ""
    @ScaledMetric(relativeTo: .largeTitle) private var size = 64.0

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value)
                .font(.system(size: size, weight: .medium))
                .tracking(-3)
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(Theme.ink)
            if !unit.isEmpty {
                Text(unit).font(Theme.Face.step).foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
    }
}

/// A row that sends a line of text: a follow-up, a starter.
struct PromptRow: View {
    let text: String
    let send: () -> Void

    var body: some View {
        Button(action: send) {
            VStack(spacing: 0) {
                Hairline()
                HStack(spacing: Theme.Space.m) {
                    Text(text)
                        .font(Theme.Face.text.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up")
                        .font(Theme.Face.fine.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 14)
            }
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityHint("Sends this")
    }
}
