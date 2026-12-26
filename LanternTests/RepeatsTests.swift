import Testing
@testable import Lantern

struct RepeatsTests {
    static let stuck = "Hello Sam, I'm not repeating \"Hello Sam\" in every sentence. That's just a pattern."

    @Test func aRepeatIsCaughtBeforeItIsShown() {
        #expect(Repeats.judge("Hello Sam, I'm not", isFinished: false, against: [Self.stuck]) == .unsure)
        #expect(Repeats.judge("Hello Sam, I'm not repeating \"Hello Sam\" in every", isFinished: false, against: [Self.stuck]) == .repeated)
        #expect(Repeats.judge("Hello Sam, a black hole", isFinished: false, against: [Self.stuck]) == .fresh)
    }

    @Test func shortAnswersMayComeUpTwice() {
        #expect(Repeats.judge("Yes, it is safe.", isFinished: true, against: ["Yes, it is safe."]) == .fresh)
        #expect(Repeats.judge("Yes", isFinished: true, against: ["Yes, it is safe to drink once it has boiled."]) == .fresh)
    }

    @Test func repeatedTurnsAreNotToldToTheModel() {
        let chat = [("Why?", Self.stuck), ("Explain it more simply", Self.stuck), ("Tell me more", Self.stuck), ("What is a black hole?", "A place where gravity is so strong that light cannot leave.")]
            .flatMap { [ChatMessage(role: .user, text: $0.0), ChatMessage(role: .assistant, text: $0.1)] }
        #expect(Repeats.removed(from: chat).map(\.text) == ["Why?", Self.stuck, "What is a black hole?", "A place where gravity is so strong that light cannot leave."])
    }

    @Test func aSecondHelloIsTakenOff() {
        #expect(Greeting.removed(from: "Hello Sam, a black hole is", name: "Sam") == "A black hole is")
        #expect(Greeting.removed(from: "Hi, Sam! Yes.", name: "Sam ") == "Yes.")
        #expect(Greeting.removed(from: "Sam, here is one more.", name: "Sam") == "Here is one more.")
        #expect(Greeting.removed(from: "Sam is your name.", name: "Sam") == "Sam is your name.")
        #expect(Greeting.removed(from: "Sam.", name: "Sam") == "Sam.")
        #expect(Greeting.removed(from: "Hello Sam.", name: "Sam") == "Hello Sam.")
        #expect(Greeting.removed(from: "Hello Samuel, yes", name: "Sam") == "Hello Samuel, yes")
        #expect(Greeting.removed(from: "Hello in Spanish is hola.", name: "Sam") == "Hello in Spanish is hola.")
        #expect(Greeting.removed(from: "Hello Sam, yes", name: "") == "Hello Sam, yes")
    }
}
