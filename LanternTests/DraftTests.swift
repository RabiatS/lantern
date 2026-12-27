import Testing
@testable import Lantern

struct DraftTests {
    @Test func theKeyboardsSendKeySends() {
        #expect(Draft.isSendKey(from: "What model are you", to: "What model are you\n"))
        #expect(Draft.isSendKey(from: "one two", to: "one\n two"))
        #expect(Draft.isSendKey(from: "", to: "\n"))
        #expect(Draft.isSendKey(from: "a\n", to: "a\n\n"))
    }

    @Test func typingAndPastingDoNot() {
        #expect(!Draft.isSendKey(from: "hell", to: "hello"))
        #expect(!Draft.isSendKey(from: "hello", to: "hell"))
        #expect(!Draft.isSendKey(from: "", to: "eggs\nmilk"))
        #expect(!Draft.isSendKey(from: "a", to: ""))
        #expect(!Draft.isSendKey(from: "a\n", to: "a"))
    }
}
