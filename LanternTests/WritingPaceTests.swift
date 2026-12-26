import Foundation
import Testing
@testable import Lantern

struct WritingPaceTests {
    @Test func theWarmerTheSlowerAndNeverStopped() {
        let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
        let rates = states.map { WritingPace.tokensPerSecond(thermal: $0, lowPower: false) }
        #expect(rates == rates.sorted(by: >))
        // Four words a second is about how fast people read.
        #expect(rates[2] * 0.75 >= 4)
        #expect(rates[3] > 0)
        #expect(WritingPace.tokensPerSecond(thermal: .nominal, lowPower: true) < rates[0])
        #expect(WritingPace.tokensPerSecond(thermal: .critical, lowPower: true) == rates[3])
    }

    @Test func thePacerHoldsBackOnlyWhileAReplyIsWritten() {
        let pacer = Pacer(), clock = ContinuousClock()
        #expect(clock.measure { for _ in 0 ..< 50 { pacer.waitForTurn() } } < .milliseconds(50))
        pacer.start()
        // 11 turns at 40 a second or slower.
        #expect(clock.measure { for _ in 0 ..< 11 { pacer.waitForTurn() } } > .milliseconds(240))
        pacer.stop()
        #expect(clock.measure { for _ in 0 ..< 50 { pacer.waitForTurn() } } < .milliseconds(50))
    }
}
