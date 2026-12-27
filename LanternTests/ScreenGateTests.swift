import Foundation
import Synchronization
import Testing
@testable import Lantern

struct ScreenGateTests {
    @Test(.timeLimit(.minutes(1))) func workStopsOffScreenAndCarriesOn() async throws {
        let gate = ScreenGate(), steps = Mutex(0)
        await gate.begin()
        let done = Task.detached {
            for _ in 0 ..< 60 {
                usleep(5_000)
                steps.withLock { $0 += 1 }
                gate.pause()
            }
            gate.end()
        }
        try await Task.sleep(for: .milliseconds(50))
        gate.close()
        #expect(gate.settle(within: 2))
        let stopped = steps.withLock { $0 }
        try await Task.sleep(for: .milliseconds(150))
        #expect(steps.withLock { $0 } == stopped)
        #expect(stopped < 60)
        gate.open()
        await done.value
        #expect(steps.withLock { $0 } == 60)
    }

    @Test func nothingWaitsWhenNothingIsWorking() {
        let gate = ScreenGate()
        gate.close()
        #expect(gate.settle(within: 0.1))
        gate.pause()
    }

    @Test(.timeLimit(.minutes(1))) func newWorkWaitsForTheScreen() async throws {
        let gate = ScreenGate(), began = Mutex(false)
        gate.close()
        let work = Task { await gate.begin(); began.withLock { $0 = true } }
        try await Task.sleep(for: .milliseconds(250))
        #expect(!began.withLock { $0 })
        gate.open()
        await work.value
        #expect(began.withLock { $0 })
    }
}
