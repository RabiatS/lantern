import Testing
@testable import Lantern

struct DraftTests {
    @Test func theKeyboardsSendKeySends() {
        #expect(Draft.sendKey(from: "What model are you", to: "What model are you\n") == "What model are you")
        #expect(Draft.sendKey(from: "one two", to: "one\n two") == "one two")
        #expect(Draft.sendKey(from: "", to: "\n") == "")
        #expect(Draft.sendKey(from: "a\n", to: "a\n\n") == "a\n")
        #expect(Draft.sendKey(from: "hi 👩‍👩‍👧", to: "hi 👩‍👩‍👧\n") == "hi 👩‍👩‍👧")
        // The last word corrected in the same moment.
        #expect(Draft.sendKey(from: "call teh", to: "call the\n") == "call the")
    }

    @Test func typingAndPastingDoNot() {
        for (old, new) in [("hell", "hello"), ("hello", "hell"), ("", "eggs\nmilk"), ("a", ""), ("a\n", "a"),
                           ("buy", "buy eggs\n"), ("", "eggs\n"), ("a b", "c d\n")] {
            #expect(Draft.sendKey(from: old, to: new) == nil, "\(old) to \(new)")
        }
    }

    /// The same letters written two ways count as equal in Swift, and once
    /// closed the app here.
    @Test func lettersWrittenTwoWaysAreSafe() {
        #expect(Draft.sendKey(from: "\u{E9}\u{E9}a", to: "e\u{301}e\u{301}") == nil)
        #expect(Draft.sendKey(from: "\u{AC01}a", to: "\u{1100}\u{1161}\u{11A8}") == nil)
    }
}
