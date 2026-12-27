import SwiftUI

/// The first screen: the lantern, one line, and six ways in.
///
/// It stays in the hierarchy while a chat is open. Asking something does not
/// swap screens; the lantern sinks to the composer, where the words are about
/// to be written, and comes back the same way.
struct HomeView: View {
    let active: Bool
    /// The keyboard is up: the shortcuts step aside and the lantern shrinks.
    var typing = false
    let light: LanternLight
    let pick: (Persona) -> Void
    let more: () -> Void
    var putKeyboardAway: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            SinkingLantern(light: light, active: active)
            HomeTitle()
                .rises(active, after: 0)
                .padding(.horizontal, Theme.Space.page)
            if !typing {
                HomeShortcuts(active: active, pick: pick, more: more)
                    .padding(.horizontal, Theme.Space.page)
                    .padding(.top, Theme.Space.m)
                    .transition(.opacity)
            }
        }
        .padding(.bottom, Theme.Space.m)
        .animation(Theme.Motion.settle, value: typing)
        // A tap or a swipe down anywhere above the keyboard also puts it away.
        .contentShape(Rectangle())
        .gesture(TapGesture().onEnded { putKeyboardAway() }, isEnabled: typing)
        .simultaneousGesture(
            DragGesture(minimumDistance: 16).onChanged { drag in
                if drag.translation.height > 16, drag.translation.height > abs(drag.translation.width) { putKeyboardAway() }
            },
            isEnabled: typing
        )
        .allowsHitTesting(active)
        .accessibilityHidden(!active)
    }
}

/// The lantern at the top of the home screen, and its trip down.
private struct SinkingLantern: View {
    let light: LanternLight
    let active: Bool
    @State private var isDark = !FirstLight.isSpent
    @State private var flares = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: LanternLight {
        if !active { return .bright }
        return isDark && !reduceMotion ? .unlit : light
    }

    var body: some View {
        LanternStage(light: shown, paused: !active, flares: flares)
            .scaleEffect(active || reduceMotion ? 1 : 0.55)
            .offset(y: active || reduceMotion ? 0 : 380)
            .animation(Theme.Motion.move, value: active)
            .opacity(active ? 1 : 0)
            // It fades late on the way down and early on the way back, so it is
            // seen travelling, and the glow has taken over by the time it goes.
            .animation(active ? .easeOut(duration: 0.4) : .easeIn(duration: 0.28).delay(0.12), value: active)
            .frame(maxHeight: .infinity)
            .task {
                guard isDark else { return }
                FirstLight.isSpent = true
                // Let the app finish opening, so the lighting is seen.
                try? await Task.sleep(for: .seconds(0.45))
                isDark = false
                if light == .resting, active, !reduceMotion { flares += 1 }
            }
    }
}

/// The lantern is lit once, when the app is opened. Coming back to the home
/// screen finds it already burning.
@MainActor
enum FirstLight {
    static var isSpent = false
}

private struct HomeTitle: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(alignment: Self.alignment, spacing: 2) {
            Text(app.guidesOnly ? "What do you need?" : "Ask anything.").titleStyle()
            Text("It all happens on this \(Platform.product).")
                .font(Theme.Face.text)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: Self.alignment, vertical: .center))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    #if os(macOS)
    private static let alignment = HorizontalAlignment.center
    #else
    private static let alignment = HorizontalAlignment.leading
    #endif
}

private struct HomeShortcuts: View {
    @Environment(AppState.self) private var app
    let active: Bool
    let pick: (Persona) -> Void
    let more: () -> Void
    private var helpers: [Persona] { app.guidesOnly ? Persona.withoutModel : Persona.onHome }
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        #if os(macOS)
        HStack(spacing: Theme.Space.page) {
            ForEach(helpers, id: \.self) { persona in
                chip(persona.title, persona.symbol) { pick(persona) }
            }
            if !app.guidesOnly { chip("More", "circle.grid.2x2", action: more) }
        }
        .frame(maxWidth: .infinity)
        .rises(active, after: 0.06)
        #else
        let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.page), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(Array(helpers.enumerated()), id: \.element) { index, persona in
                tile(persona.title, persona.symbol) { pick(persona) }
                    .rises(active, after: 0.05 + 0.04 * Double(index / 2))
            }
            if !app.guidesOnly {
                tile("More", "circle.grid.2x2", action: more)
                    .rises(active, after: 0.13)
            }
        }
        #endif
    }

    #if os(macOS)
    private func chip(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: symbol).foregroundStyle(Theme.flame)
                Text(title).foregroundStyle(Theme.ink)
            }
            .font(Theme.Face.text.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .frame(minHeight: 44)
        }
        .buttonStyle(RowButtonStyle())
    }
    #else
    private func tile(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Hairline()
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: symbol)
                        .font(Theme.Face.text)
                        .foregroundStyle(Theme.flame)
                        .frame(minWidth: 30)
                    Text(title)
                        .font(Theme.Face.text.weight(.medium))
                        .foregroundStyle(Theme.ink)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 49)
            }
        }
        .buttonStyle(RowButtonStyle())
    }
    #endif
}

/// Arrive from a few points below, one after another; leave together, at once.
private struct Rises: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .animation(shown ? Theme.Motion.settle.delay(0.18 + delay) : .easeOut(duration: 0.18), value: shown)
    }
}

private extension View {
    func rises(_ shown: Bool, after delay: Double) -> some View {
        modifier(Rises(shown: shown, delay: delay))
    }
}

/// A helper before the first question: what it is for and three ways to start.
struct HelperStart: View {
    @Environment(AppState.self) private var app
    let persona: Persona
    let send: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(persona.title).titleStyle()
                .accessibilityAddTraits(.isHeader)
            Text(persona.summary + ".")
                .font(Theme.Face.text)
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
            if let reason = Emergency.reason(for: persona) {
                EmergencyCard(reason: reason).padding(.top, Theme.Space.page)
            }
            VStack(spacing: 0) {
                ForEach(app.starters(for: persona), id: \.self) { line in
                    PromptRow(text: line) { send(line) }
                }
                Hairline()
            }
            .padding(.top, Theme.Space.xl)
            if persona.guide != nil {
                Label("Answers from a written guide inside the app, not from the model's memory.", systemImage: "book.closed")
                    .font(Theme.Face.note)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, Theme.Space.l)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
