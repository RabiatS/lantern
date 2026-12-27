import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// iOS ends an app that gives the graphics chip work from the background, and
/// the library that drives the chip cannot catch it. So everything that uses
/// the chip stops at this gate between steps: it closes as the app leaves the
/// screen and opens when it returns, and the work carries on where it was.
nonisolated final class ScreenGate: @unchecked Sendable {
    static let shared = ScreenGate()

    private let condition = NSCondition()
    private var isOpen = true
    /// Pieces of work under way, and how many of them are waiting here.
    private var working = 0
    private var waiting = 0

    /// Wait for the screen, then count as working until `end`.
    func begin() async {
        while !tryBegin() { try? await Task.sleep(for: .milliseconds(100)) }
    }

    private func tryBegin() -> Bool {
        condition.withLock {
            if isOpen { working += 1 }
            return isOpen
        }
    }

    func end() {
        condition.withLock {
            working -= 1
            condition.broadcast()
        }
    }

    /// Called between steps, on the working thread. Returns at once while the
    /// app is on screen.
    func pause() {
        condition.withLock {
            guard !isOpen, working > 0 else { return }
            waiting += 1
            condition.broadcast()
            while !isOpen { condition.wait() }
            waiting -= 1
        }
    }

    func close() { condition.withLock { isOpen = false } }

    func open() {
        condition.withLock {
            isOpen = true
            condition.broadcast()
        }
    }

    /// Whether every piece of work stopped within the time given.
    @discardableResult
    func settle(within seconds: TimeInterval) -> Bool {
        let limit = Date(timeIntervalSinceNow: seconds)
        return condition.withLock {
            while waiting < working { if !condition.wait(until: limit) { return waiting >= working } }
            return true
        }
    }

    /// Follow the app on and off the screen.
    @MainActor
    func watch() {
        #if os(iOS)
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [self] _ in close() }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [self] _ in open() }
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [self] _ in
            close()
            // The chip may be used until this returns, so let the step under
            // way finish. The next word was already handed over: give it a moment.
            if condition.withLock({ working > 0 }) {
                let settled = settle(within: 2)
                #if DEBUG
                FileHandle.standardError.write("probe: left the screen mid-work, settled=\(settled)\n".data(using: .utf8)!)
                #else
                _ = settled
                #endif
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        #endif
    }
}
