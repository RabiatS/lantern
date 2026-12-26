import Foundation

/// Things to tap after a reply, so a person with cold hands or a bleeding
/// friend does not have to type. Written here instead of by the model: they
/// appear at once, cost no battery, and can never be strange.
nonisolated enum FollowUps {
    static func after(_ reply: String, persona: Persona) -> [String] {
        let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.hasPrefix("(no reply:") else { return [] }
        if asksYesOrNo(text) { return ["Yes", "No", "I am not sure"] }
        // Nothing to explain or add to after "Hello."
        if persona == .general, text.split(whereSeparator: \.isWhitespace).count < 6 { return [] }
        switch persona {
        case .firstAid: return ["It is getting worse", "What should I watch for?"]
        case .roadside: return ["That did not work", "Is it safe to drive?"]
        case .outdoors: return ["That did not work", "How do I signal for help?"]
        case .travel: return ["Say it more politely", "What might they say back?"]
        case .tutor: return ["Show me an example", "Give me one to try"]
        case .curious, .electronicsTutor: return ["Explain it more simply", "Give me an example"]
        case .dayOut: return ["What did I forget?", "Make it shorter"]
        case .calm: return ["Try something else", "Stay and talk"]
        case .fieldNotes: return ["Make it shorter", "Turn it into a to-do list"]
        case .general: return ["Explain it more simply", "Tell me more"]
        }
    }

    private static let openers: Set<String> = [
        "is", "are", "was", "were", "do", "does", "did", "can", "could", "has", "have", "will", "would", "should",
    ]

    /// True when the last sentence is a question that yes or no answers.
    /// "Is it red or white?" is not one.
    static func asksYesOrNo(_ text: String) -> Bool {
        guard text.hasSuffix("?") else { return false }
        let last = text.dropLast()
            .split(whereSeparator: { ".!?\n:".contains($0) })
            .last.map(String.init) ?? ""
        let words = last.lowercased()
            .split(whereSeparator: { !$0.isLetter && $0 != "'" })
            .map(String.init)
        guard let first = words.first, openers.contains(first) else { return false }
        return !words.contains("or")
    }
}
