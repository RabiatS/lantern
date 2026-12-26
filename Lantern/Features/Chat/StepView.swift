import SwiftUI

/// One step of a reply at a time, in type big enough to read from the floor
/// next to someone. Large targets, nothing to scroll past.
struct StepView: View {
    let title: String
    let steps: [ReplyStep]
    /// Where the words come from, when they are a guide's and not the model's.
    var origin: String?
    var offersCall = false
    @State private var index = 0
    /// Each step is spoken as it comes up. It waits for "Next step" and never
    /// moves on by itself: only the person knows when a step is done.
    @State private var speaks = false
    @State private var readingId = UUID()
    @Environment(AppState.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var step: ReplyStep { steps[index] }
    private var isLast: Bool { index == steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            progress.padding(.top, Theme.Space.xl)
            ScrollView {
                StepWords(step: step)
                    .id(index)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 36)
            }
            .scrollBounceBehavior(.basedOnSize)
            StepNext(line: isLast ? (offersCall ? "Stay with them until help arrives." : "That was the last one.") : steps[index + 1].spoken,
                     label: isLast ? "After that" : "Then")
            controls.padding(.top, Theme.Space.xl)
            if offersCall { EmergencyLink().padding(.top, Theme.Space.s) }
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.vertical, Theme.Space.m)
        .readableColumn()
        .background {
            ZStack {
                Theme.background
                WritingGlow(active: true)
            }
            .ignoresSafeArea()
        }
        .sensoryFeedback(.selection, trigger: index)
        .onAppear { app.speaker.stop() }
        .onDisappear { app.speaker.stop() }
        .onChange(of: index) { if speaks { speak() } }
        .onChange(of: scenePhase) { if scenePhase == .background { app.speaker.stop() } }
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #else
        .frame(width: 620, height: 680)
        #endif
    }

    private var header: some View {
        ZStack {
            Text(title).font(Theme.Face.head).foregroundStyle(Theme.ink)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(Theme.Face.text.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .controlGlass(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
                Spacer()
                Button { toggleSpeech() } label: {
                    Image(systemName: speaks ? "speaker.wave.2.fill" : "speaker.wave.2")
                        .font(Theme.Face.text.weight(.semibold))
                        .foregroundStyle(speaks ? Theme.flameText : Theme.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .controlGlass(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Read each step aloud")
                .accessibilityAddTraits(speaks ? .isSelected : [])
                #if os(macOS)
                .help("Read each step aloud")
                #endif
            }
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Step \(index + 1) of \(steps.count)")
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.flameText)
                    .contentTransition(.numericText())
                Spacer(minLength: Theme.Space.m)
                if let origin { Text(origin).foregroundStyle(Theme.muted) }
            }
            .font(Theme.Face.text)
            GeometryReader { room in
                Capsule().fill(Theme.fill)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Theme.flame)
                            .frame(width: room.size.width * Double(index + 1) / Double(steps.count))
                    }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        HStack(spacing: Theme.Space.m) {
            Button { move(to: index - 1) } label: {
                Image(systemName: "chevron.left")
                    .font(Theme.Face.step.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 64, height: 64)
                    .controlGlass(Circle())
            }
            .buttonStyle(.plain)
            .disabled(index == 0)
            .opacity(index == 0 ? 0.4 : 1)
            .accessibilityLabel("Previous step")
            Button { isLast ? move(to: 0) : move(to: index + 1) } label: {
                Text(isLast ? "Start again" : "Next step")
                    .font(Theme.Face.step.weight(.semibold))
                    .frame(minHeight: 48)
            }
            .buttonStyle(WideButtonStyle())
            .keyboardShortcut(.defaultAction)
        }
    }

    private func toggleSpeech() {
        speaks.toggle()
        if speaks { speak() } else { app.speaker.stop() }
    }

    private func speak() {
        app.speaker.read([SpokenReply.line(for: step, number: index + 1)], as: readingId)
    }

    private func move(to next: Int) {
        guard steps.indices.contains(next) else { return }
        withAnimation(Theme.Motion.settle) { index = next }
    }
}

nonisolated extension ReplyStep {
    /// The step in one line, whichever half of it was written.
    var spoken: String { head.isEmpty ? detail : head }
}

private struct StepWords: View {
    let step: ReplyStep
    @ScaledMetric(relativeTo: .largeTitle) private var large = 50.0
    @ScaledMetric(relativeTo: .largeTitle) private var medium = 34.0

    var body: some View {
        let isLong = step.spoken.count > 48
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text(step.spoken)
                .font(.system(size: isLong ? medium : large, weight: .semibold))
                .tracking(isLong ? -0.9 : -1.8)
                .foregroundStyle(Theme.ink)
            if !step.head.isEmpty, !step.detail.isEmpty {
                Text(step.detail)
                    .font(Theme.Face.lead)
                    .foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StepNext: View {
    let line: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Hairline().padding(.bottom, Theme.Space.m)
            Text(label).foregroundStyle(Theme.muted)
            Text(line).foregroundStyle(Theme.ink).lineLimit(2)
        }
        .font(Theme.Face.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
