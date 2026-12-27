import SwiftUI

/// What the lantern is showing. It is the app's one status light: a person can
/// tell from across a room whether Lantern is ready, busy or still filling.
nonisolated enum LanternLight: Equatable, Sendable {
    /// No model here yet.
    case unlit
    /// A model is downloading; the light rises with it, 0 to 1.
    case filling(Double)
    /// Ready. Breathes slowly.
    case resting
    /// Writing.
    case bright

    var label: String {
        switch self {
        case .unlit: "Lantern, unlit. No model here yet."
        case .filling(let part): "Lantern, filling. \(Int(part * 100)) percent downloaded."
        case .resting: "Lantern, lit and ready."
        case .bright: "Lantern, writing."
        }
    }
}

/// The glass lantern: three renders of the same object, unlit, lit and bright,
/// crossfaded. Pictures instead of a live shader on purpose. The graphics chip
/// is the thing that writes the replies, and the light should not cost it any.
struct LanternGlass: View {
    let light: LanternLight
    /// Stop the breathing when the lantern is off screen.
    var paused = false
    /// Goes up by one to make the light catch: a swell to full, then rest.
    var flares = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the glass sits inside the square picture, as fractions of its side.
    static let bodyTop = 0.13, bodyBottom = 0.825

    private var lit: Double {
        switch light {
        case .unlit: 0
        case .filling(let part): part > 0 ? 0.55 + 0.45 * part : 0
        case .resting, .bright: 1
        }
    }

    private var level: Double {
        switch light {
        case .unlit: 0
        case .filling(let part): part
        case .resting, .bright: 1
        }
    }

    var body: some View {
        ZStack {
            Image(.lanternUnlit).resizable()
            Image(.lanternResting).resizable()
                .mask(FillLevel(level: level))
                .opacity(lit)
            if light == .resting || light == .bright {
                Breathing(paused: paused || reduceMotion, steady: light == .bright) {
                    Image(.lanternBright).resizable()
                }
                .transition(.opacity)
            }
            if flares > 0 { Flare(count: flares) }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(Theme.Motion.light, value: light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(light.label)
        .accessibilityAddTraits(.isImage)
    }
}

/// The moment a lantern is lit: the light swells to full and eases back. Runs
/// once, then costs nothing.
private struct Flare: View {
    let count: Int
    @State private var caught = 0

    var body: some View {
        Image(.lanternBright).resizable()
            .keyframeAnimator(initialValue: 0.0, trigger: caught) { picture, light in
                picture.opacity(light)
            } keyframes: { _ in
                KeyframeTrack {
                    // The glass fills first; the glow follows it up.
                    LinearKeyframe(0, duration: 0.3)
                    CubicKeyframe(1, duration: 0.9)
                    LinearKeyframe(1, duration: 0.25)
                    CubicKeyframe(0, duration: 1.6)
                }
            }
            .onAppear { caught = count }
            .onChange(of: count) { caught = count }
    }
}

/// Fades its content in and out, one breath every four and a half seconds, and
/// comes to rest after a few. A screen left open should cost nothing: an
/// animation that never ends keeps the processor and the display awake.
private struct Breathing<Content: View>: View {
    let paused: Bool
    let steady: Bool
    @ViewBuilder let content: Content
    @State private var began = Date.now
    @State private var isResting = false
    @Environment(\.scenePhase) private var scenePhase

    private static var breath: Double { 4.5 }
    private static var breaths: Double { 5 }

    private var isStill: Bool { paused || steady || scenePhase == .background }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: isStill || isResting)) { timeline in
            let wave = 0.5 - 0.5 * cos(timeline.date.timeIntervalSince(began) * 2 * .pi / Self.breath)
            content.opacity(steady ? 1 : paused ? 0.2 : isResting ? 0 : 0.6 * wave)
        }
        // Runs again whenever the lantern comes back into view.
        .task(id: isStill) {
            guard !isStill else { return }
            began = .now
            isResting = false
            // Ends at the bottom of a breath, so stopping does not show.
            try? await Task.sleep(for: .seconds(Self.breath * Self.breaths))
            if !Task.isCancelled { isResting = true }
        }
    }
}

/// Shows the picture below a soft line that rises from the bottom of the glass.
private struct FillLevel: View, Animatable {
    var level: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        let line = LanternGlass.bodyBottom - (LanternGlass.bodyBottom - LanternGlass.bodyTop + 0.14) * level
        LinearGradient(
            stops: [
                .init(color: .clear, location: max(0, line - 0.07)),
                .init(color: .black, location: min(1, max(0.001, line + 0.07))),
            ],
            startPoint: .top, endPoint: .bottom)
    }
}

/// The lantern sized so its glass fills whatever room it is given, however
/// tall the text under it grows.
struct LanternStage: View {
    let light: LanternLight
    var paused = false
    var flares = 0

    var body: some View {
        GeometryReader { room in
            let side = min(room.size.height / 0.74, room.size.width * 1.5, 780)
            LanternGlass(light: light, paused: paused, flares: flares)
                .frame(width: side, height: side)
                .position(x: room.size.width / 2, y: room.size.height / 2 + side * 0.0225)
        }
        .allowsHitTesting(false)
    }
}

/// Where the lantern goes while it writes: a warm pool of light under the
/// composer until the reply is done. It rises, then holds still. The graphics
/// chip is busiest now, and moving light behind glass makes it redraw both.
struct WritingGlow: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { room in
            Ellipse()
                .fill(EllipticalGradient(
                    stops: [
                        .init(color: Theme.glow.opacity(0.56), location: 0),
                        .init(color: Theme.glow.opacity(0.25), location: 0.52),
                        .init(color: Theme.glow.opacity(0), location: 1),
                    ],
                    center: .center))
                .frame(width: min(room.size.width + 120, 1100), height: 340)
                .position(x: room.size.width / 2, y: room.size.height - 20)
        }
        .opacity(active ? 1 : 0)
        .scaleEffect(active || reduceMotion ? 1 : 0.7, anchor: .bottom)
        .animation(active ? Theme.Motion.move : .easeOut(duration: 0.8), value: active)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
