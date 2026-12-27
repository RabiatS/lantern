import Foundation
import Synchronization

/// How fast a reply is allowed to be written.
///
/// Left alone, the graphics chip writes as fast as it can, many times faster
/// than anyone reads, at full power until it is done. Resting it briefly between
/// words keeps the text well ahead of the reader and the phone cooler, and it
/// rests longer the warmer the device already is.
nonisolated enum WritingPace {
    /// Words a second is about three quarters of this. People read about four.
    static func tokensPerSecond(thermal: ProcessInfo.ThermalState, lowPower: Bool) -> Double {
        let byHeat: Double = switch thermal {
        case .nominal: 40
        case .fair: 28
        case .serious: 16
        case .critical: 8
        @unknown default: 16
        }
        return lowPower ? min(byHeat, 20) : byHeat
    }

    static func current() -> Double {
        #if DEBUG
        if let pace = LaunchArguments.value(for: "pace").flatMap(Double.init) { return pace }
        #endif
        let process = ProcessInfo.processInfo
        return tokensPerSecond(thermal: process.thermalState, lowPower: process.isLowPowerModeEnabled)
    }
}

/// Holds the model's writing loop to the pace. The loop belongs to the library
/// and offers no hook, but it turns every token into text through our tokenizer,
/// so that is where it waits. Idle unless a reply is being written: the
/// benchmark, summaries and reading the question all run at full speed.
nonisolated final class Pacer: Sendable {
    private struct Schedule {
        var isOn = false
        var next = ContinuousClock.now
        var interval = Duration.zero
        var count = 0
    }

    private let schedule = Mutex(Schedule())

    func start() { schedule.withLock { $0 = Schedule(isOn: true) } }
    func stop() { schedule.withLock { $0.isOn = false } }

    /// Called once per token, on the writing thread.
    func waitForTurn() {
        ScreenGate.shared.pause()
        let wait: Duration = schedule.withLock { state in
            guard state.isOn else { return .zero }
            // The device warms up during a long reply, so look again as it goes.
            if state.count % 16 == 0 {
                let rate = WritingPace.current()
                state.interval = rate > 0 ? .seconds(1 / rate) : .zero
            }
            state.count += 1
            let now = ContinuousClock.now
            // Never sprint to make up for a slow stretch.
            state.next = max(now, state.next + state.interval)
            return state.next - now
        }
        guard wait > .milliseconds(1) else { return }
        Thread.sleep(forTimeInterval: wait / .seconds(1))
    }
}
