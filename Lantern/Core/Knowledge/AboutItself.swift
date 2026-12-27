import Foundation

/// "What model are you?" and "Who made you?", answered by the app.
///
/// A small model does not know what it is and will name whichever company it
/// read about most, so this never reaches one. Only a message that is nothing
/// but the question counts: anything longer is for the model or the guides.
nonisolated enum AboutItself {
    /// Who is writing the answers right now.
    enum Writer: Equatable {
        case model(ModelEntry)
        case apple
        case guides
    }

    static func answer(to message: String, writer: Writer, device: String) -> String? {
        guard asks(message) else { return nil }
        let start = "This is Lantern, an app that works on your \(device) with no internet. "
        switch writer {
        case .guides:
            return start + "There is no AI model running here. The answers come from guides and phrases written into the app."
        case .apple:
            return start + "The answers are written by Apple's own model, the one behind Apple Intelligence."
        case .model(let entry):
            guard let maker = maker(of: entry) else {
                return start + "The answers are written by \(entry.displayName), a model you added from Hugging Face."
            }
            return start + "The answers are written by \(entry.displayName), an open model made by \(maker)."
        }
    }

    /// Only for the models that ship in the list. An added one could be anyone's.
    static func maker(of entry: ModelEntry) -> String? {
        guard ModelCatalog.builtIn.contains(where: { $0.id == entry.id }) else { return nil }
        return switch entry.family {
        case "Llama": "Meta"
        case "Qwen": "Alibaba"
        case "Phi": "Microsoft"
        case "SmolVLM": "Hugging Face"
        default: nil
        }
    }

    static func asks(_ message: String) -> Bool {
        guard message.utf16.count <= 120 else { return false }
        let words = message.lowercased()
            .replacingOccurrences(of: "[’']", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[^\\p{L}\\p{M}\\p{N}]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return words.range(of: pattern, options: .regularExpression) != nil
    }

    private static let company = "(anthropic|open ?ai|google|meta|facebook|microsoft|apple|alibaba|mistral|deepseek|hugging ?face|x ?ai)"
    private static let assistant = "(claude|chat ?gpt|gpt( ?[0-9]+)?|gemini|siri|copilot|grok|llama|qwen|phi|mistral|deepseek|alexa|apple intelligence)"
    private static let pattern: String = {
        let kind = "((ai|language|llm|kind of|type of) )*(model|llm|ai|version|chatbot|assistant)"
        let questions = [
            "(what|which) \(kind) (are|r) (you|u)( using| running| running on)?",
            "(what|which) \(kind) (is|am i) (this|it|using|talking to|speaking to)",
            "(what|which) \(kind) (do|does) (you|u|this|lantern|this app|it) (use|run|run on)",
            "(what|which) \(kind) (is|are) (this|this app|lantern|you) (using|running|running on)",
            "(who|what|which) (company )?(made|makes|built|created|developed|trained|designed|owns|programmed) (you|u|this|this app|lantern)",
            "who (are|r) (you|u)( made| built| created| developed| trained) by",
            "(who|what) (are|r) (you|u)",
            "(whats|what is) your (name|model)",
            "(are|r|were) (you|u) (made|built|created|developed|trained|owned) by \(company)",
            "(are|r) (you|u) (really |actually |just )?(from )?(\(assistant)|\(company))",
            "(are|r) (you|u) (really |actually |just )?(an? )?(ai|robot|bot|chatbot|human|person|real person)",
        ]
        let before = "((hi|hey|hello|ok|okay|so|and|but|wait|lantern|please|can you tell me|tell me) )*"
        let after = "( (exactly|really|actually|then|now|again|please|lantern|right now|by the way|btw))*"
        return "^\(before)(\(questions.joined(separator: "|")))\(after)$"
    }()
}
