import Foundation

/// Small models get stuck: once a reply has been given twice, the chat itself
/// teaches the model to give it again, whatever is asked. This spots a reply
/// that is turning into an earlier one, and takes the repeats out of what the
/// model is told next.
nonisolated enum Repeats {
    /// This many opening words in common is no accident.
    static let telling = 8

    enum Judgement { case fresh, unsure, repeated }

    /// Judge a reply from its opening, while it is being written. "Unsure" means
    /// it matches an earlier one so far and is too short to tell.
    static func judge(_ reply: String, isFinished: Bool, against earlier: [String]) -> Judgement {
        let words = openingWords(reply, whole: isFinished)
        guard !words.isEmpty else { return .unsure }
        for other in earlier {
            let before = openingWords(other, whole: true)
            // Short answers such as "Yes, it is." may well come up twice.
            guard before.count == telling, words == Array(before.prefix(words.count)) else { continue }
            if words.count == telling { return .repeated }
            if !isFinished { return .unsure }
        }
        return .fresh
    }

    /// The conversation without the turns whose reply repeats an earlier one.
    static func removed(from messages: [ChatMessage]) -> [ChatMessage] {
        var kept: [ChatMessage] = []
        var said: [String] = []
        for message in messages {
            if message.role == .assistant {
                if judge(message.text, isFinished: true, against: said) == .repeated {
                    if kept.last?.role == .user { kept.removeLast() }
                    continue
                }
                said.append(message.text)
            }
            kept.append(message)
        }
        return kept
    }

    private static func openingWords(_ text: String, whole: Bool) -> [String] {
        // Enough letters for eight words; the rest of a long reply is not read.
        var words = text.prefix(300).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        // The last word may still be growing.
        if !whole, text.last?.isLetter == true || text.last?.isNumber == true { words = Array(words.dropLast()) }
        return Array(words.prefix(telling))
    }
}

/// Takes "Hello Sam," or just "Sam," off the front of a reply that has more
/// to say.
nonisolated enum Greeting {
    static func removed(from reply: String, name: String) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return reply }
        let hello = /^\s*(?:hello|hi|hey|dear)(?:\s+there)?[\s,]+/.ignoresCase()
        let rest = reply.prefixMatch(of: hello).map { reply[$0.range.upperBound...] } ?? reply.drop(while: \.isWhitespace)
        guard rest.lowercased().hasPrefix(name.lowercased()) else { return reply }
        let after = rest.dropFirst(name.count)
        // "Hi Samuel" is not "Hi Sam".
        guard let mark = after.first, ",.!:\n".contains(mark) else { return reply }
        let words = after.drop { ",.!: \n".contains($0) }
        // A greeting on its own stays: it may be all there is.
        guard let first = words.first else { return reply }
        return first.uppercased() + words.dropFirst()
    }
}
