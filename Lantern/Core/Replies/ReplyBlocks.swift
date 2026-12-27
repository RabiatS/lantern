import Foundation

/// One numbered line of a reply, split into the thing to do and the words
/// around it, so the thing to do can be read at arm's length.
nonisolated struct ReplyStep: Equatable, Sendable, Identifiable {
    let number: Int
    let head: String
    let detail: String
    /// The whole line as it was written.
    var sentence = ""

    var id: Int { number }
}

/// A reply cut into the pieces the screen draws differently.
nonisolated enum ReplyBlock: Equatable, Sendable {
    case text(String)
    case step(ReplyStep)
}

nonisolated enum ReplyBlocks {
    /// Longer than this and a headline stops being one.
    static let longestHead = 80

    static func parse(_ text: String) -> [ReplyBlock] {
        var blocks: [ReplyBlock] = []
        var prose: [String] = []
        var inFence = false
        var number = 0

        func flush() {
            let joined = prose.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { blocks.append(.text(joined)) }
            prose.removeAll()
        }

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { inFence.toggle() }
            if !inFence, let item = numbered(line) {
                flush()
                // Small models often write "1." on every line. Count for them
                // unless they are counting themselves.
                number = item.number > number ? item.number : number + 1
                let (head, detail) = split(item.text)
                blocks.append(.step(ReplyStep(number: number, head: head, detail: detail)))
            } else {
                prose.append(line)
            }
        }
        flush()
        return blocks
    }

    /// A reply still being written, holding back whatever the next few letters
    /// could change, so words already on the screen stay where they are: half a
    /// word, a list mark with nothing after it, and the opening of a step until
    /// it is clear whether it is a headline.
    static func parse(writing text: String) -> [ReplyBlock] {
        let shown = settled(text)
        var blocks = parse(shown)
        guard let last = blocks.last else { return blocks }
        switch last {
        case .text(let words):
            blocks[blocks.count - 1] = .text(closingMarks(words))
        case .step(let step):
            let line = shown.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
            if let item = numbered(line), !isDecided(item.text, line: line) {
                blocks[blocks.count - 1] = .step(ReplyStep(number: step.number, head: "", detail: ""))
            }
        }
        return blocks
    }

    /// The text up to its last whole word, without a trailing bare list mark.
    private static func settled(_ text: String) -> String {
        let tail = text.reversed().prefix { !$0.isWhitespace }.count
        let fragment = text.suffix(tail)
        // Chinese, Japanese and Thai have no spaces to wait for.
        let spaced = fragment.unicodeScalars.allSatisfy { $0.value < 0x0E00 }
        var shown = spaced ? String(text.dropLast(tail)) : text
        let lineStart = shown.lastIndex(of: "\n").map { shown.index(after: $0) } ?? shown.startIndex
        let line = shown[lineStart...].trimmingCharacters(in: .whitespaces)
        let isMark = !line.isEmpty && (line.allSatisfy { "-*+#".contains($0) }
            || (line.count <= 3 && line.first!.isNumber && ".)".contains(line.last!)))
        if isMark { shown = String(shown[..<lineStart]) }
        return shown
    }

    /// Whether more words could still change how a step's opening is drawn.
    private static func isDecided(_ words: String, line: String) -> Bool {
        if tidy(words).count > longestHead { return true }
        if words.hasPrefix("**") { return words.dropFirst(2).contains("**") }
        return !split(line.hasSuffix(" ") ? words + " " : words).detail.isEmpty || endsHead(words)
    }

    /// The headline is complete and only its explanation is still to come.
    private static func endsHead(_ words: String) -> Bool {
        words.count > 3 && ".:;".contains(words.last!)
    }

    /// Close bold and code that the reply has opened but not finished, so the
    /// marks never show and then vanish.
    private static func closingMarks(_ words: String) -> String {
        var words = words
        for mark in ["**", "`"] where !words.contains("```") {
            guard words.components(separatedBy: mark).count.isMultiple(of: 2) else { continue }
            words = words.trimmingCharacters(in: .whitespacesAndNewlines)
            words = words.hasSuffix(mark) ? String(words.dropLast(mark.count)) : words + mark
        }
        return words
    }

    /// The steps of a reply, when it has enough of them to walk through.
    static func steps(in text: String) -> [ReplyStep] {
        let steps = parse(text).compactMap { block -> ReplyStep? in
            if case .step(let step) = block { return step }
            return nil
        }
        return steps.count >= 2 ? steps : []
    }

    /// A guide passage as steps, a sentence each, in the guide's own words.
    /// Used where a wrong word could hurt someone: a small model rewriting a
    /// passage sometimes drops a step or turns one around.
    static func steps(fromGuide text: String) -> [ReplyStep] {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            let words = (sentence ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !words.isEmpty { sentences.append(words) }
        }
        // "A deep cut that will not stop bleeding." names the problem, which
        // the title already does. Start with something to do.
        if let first = sentences.first, first.hasPrefix("A ") || first.hasPrefix("An "), sentences.count > 2 {
            sentences.removeFirst()
        }
        return sentences.enumerated().map { index, sentence in
            let (head, detail) = split(sentence)
            return ReplyStep(number: index + 1, head: head, detail: detail, sentence: sentence)
        }
    }

    /// The same steps as a reply, one numbered line each.
    static func numbered(fromGuide text: String) -> String {
        steps(fromGuide: text).map { "\($0.number). \($0.sentence)" }.joined(separator: "\n")
    }

    /// "2. Press hard" or "2) Press hard". A year or a price is not a step.
    private static func numbered(_ line: String) -> (number: Int, text: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let digits = trimmed.prefix { $0.isASCII && $0.isNumber }
        guard (1 ... 2).contains(digits.count), let number = Int(digits), number > 0 else { return nil }
        let rest = trimmed.dropFirst(digits.count)
        guard let mark = rest.first, mark == "." || mark == ")", rest.dropFirst().first == " " else { return nil }
        let text = rest.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (number, text)
    }

    /// The first sentence is the thing to do; the rest explains it.
    static func split(_ text: String) -> (head: String, detail: String) {
        // "**Apply pressure**: use a clean cloth"
        if text.hasPrefix("**"), let close = text.dropFirst(2).range(of: "**") {
            let head = text[text.index(text.startIndex, offsetBy: 2) ..< close.lowerBound]
            let detail = text[close.upperBound...].drop { ":. -".contains($0) }
            return (tidy(String(head)), tidy(String(detail)))
        }
        let plain = tidy(text)
        // The earliest mark wins, so a headline does not change as more arrives.
        let breaks = [". ", ": ", "; "].compactMap { mark -> (mark: String, range: Range<String.Index>)? in
            guard let range = plain.range(of: mark) else { return nil }
            let length = plain.distance(from: plain.startIndex, to: range.lowerBound)
            return length > 2 && length <= longestHead ? (mark, range) : nil
        }
        if let first = breaks.min(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            let head = String(plain[..<first.range.lowerBound])
            return (first.mark == ". " ? head + "." : head, capitalised(String(plain[first.range.upperBound...])))
        }
        return plain.count <= longestHead ? (plain, "") : ("", plain)
    }

    private static func tidy(_ text: String) -> String {
        let cleaned = text.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.hasSuffix(":") ? String(cleaned.dropLast()) : cleaned
    }

    private static func capitalised(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
