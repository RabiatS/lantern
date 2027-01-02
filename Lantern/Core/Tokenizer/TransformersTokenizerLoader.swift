import Foundation
import MLXLMCommon
import Tokenizers

/// Pairs the tokenizer with whichever model is loaded by reading it from the
/// model's own folder: `tokenizer.json`, `tokenizer_config.json` and the chat
/// template all ship in the same repository revision as the weights, so they can
/// never drift apart. This is the hand-written form of what the MLXHuggingFace
/// macros expand to, without the macro build.
nonisolated struct TransformersTokenizerLoader: TokenizerLoader {
    let pacer: Pacer
    /// Added by the person, so not one that was tried before it was offered.
    var isAdded = false

    /// The library ends the app on a kind it does not know, rather than throw.
    private static let knownDecoders: Set<String> = ["Sequence", "WordPiece", "ByteLevel", "Replace", "ByteFallback", "Fuse", "Strip", "Metaspace"]

    static func canDecode(_ tokenizer: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: tokenizer) as? [String: Any] else { return false }
        func isKnown(_ value: Any?) -> Bool {
            guard let decoder = value as? [String: Any], let type = decoder["type"] as? String else { return true }
            guard knownDecoders.contains(type), type != "WordPiece" || decoder["prefix"] is String else { return false }
            if type == "Strip", !(decoder["content"] is String && decoder["start"] is NSNumber && decoder["stop"] is NSNumber) { return false }
            return (decoder["decoders"] as? [Any])?.allSatisfy(isKnown) ?? (type != "Sequence")
        }
        return isKnown(root["decoder"])
    }

    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        if isAdded, let file = try? Data(contentsOf: directory.appending(path: "tokenizer.json")), !Self.canDecode(file) {
            throw CustomModelError.unreadableTokenizer
        }
        let upstream = try await Tokenizers.AutoTokenizer.from(modelFolder: directory)
        return TokenizerBridge(upstream, pacer: pacer)
    }
}

nonisolated private struct TokenizerBridge: MLXLMCommon.Tokenizer {
    private let upstream: any Tokenizers.Tokenizer
    private let pacer: Pacer

    init(_ upstream: any Tokenizers.Tokenizer, pacer: Pacer) {
        self.upstream = upstream
        self.pacer = pacer
    }

    func encode(text: String, addSpecialTokens: Bool) -> [Int] {
        upstream.encode(text: text, addSpecialTokens: addSpecialTokens)
    }

    func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
        pacer.waitForTurn()
        return upstream.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
    }

    func convertTokenToId(_ token: String) -> Int? {
        upstream.convertTokenToId(token)
    }

    func convertIdToToken(_ id: Int) -> String? {
        upstream.convertIdToToken(id)
    }

    var bosToken: String? { upstream.bosToken }
    var eosToken: String? { upstream.eosToken }
    var unknownToken: String? { upstream.unknownToken }

    func applyChatTemplate(
        messages: [[String: any Sendable]],
        tools: [[String: any Sendable]]?,
        additionalContext: [String: any Sendable]?
    ) throws -> [Int] {
        do {
            return try upstream.applyChatTemplate(
                messages: messages, tools: tools, additionalContext: additionalContext)
        } catch Tokenizers.TokenizerError.missingChatTemplate {
            throw MLXLMCommon.TokenizerError.missingChatTemplate
        }
    }
}
