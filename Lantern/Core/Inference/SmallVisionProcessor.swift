import Foundation
import MLXLMCommon
import MLXVLM

/// Gets a picture ready for SmolVLM 500M.
///
/// The library's own choice for this model shrinks every picture to 384 points
/// and marks its place with another model's token. SmolVLM 500M reads 512, so
/// every photo ended in an error. The same family's newer path does it right
/// and only misses one setting, for video, which Lantern does not use.
nonisolated struct SmallVisionProcessor: UserInputProcessor {
    private let base: SmolVLMProcessor

    /// The size of the pieces a picture is cut into, which the model has fixed.
    static let pieceSide = 512
    /// At most two by two pieces and one of the whole: enough for a label, and
    /// about 350 tokens. The model's own 2048 would be seventeen.
    static let longestSide = 1024

    init(settings: Data, tokenizer: any Tokenizer) throws {
        base = SmolVLMProcessor(try JSONDecoder().decode(SmolVLMProcessorConfiguration.self, from: Self.complete(settings)), tokenizer: tokenizer)
    }

    /// Lantern's limits and the missing setting, over what the model came with.
    static func complete(_ settings: Data) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: settings, options: .json5Allowed) as? [String: Any],
              fits(root) else { throw CustomModelError.unreadableConfig }
        root["size"] = ["longest_edge": longestSide]
        root["video_sampling"] = ["fps": 1, "max_frames": 1]
        return try JSONSerialization.data(withJSONObject: root)
    }

    static func fits(_ settings: [String: Any]) -> Bool {
        ((settings["max_image_size"] as? [String: Any])?["longest_edge"] as? NSNumber)?.intValue == pieceSide
            && (settings["image_seq_len"] as? NSNumber)?.intValue ?? 64 == 64
    }

    /// Whether a model of this family is the shape this can feed. Another shape
    /// fails on the first photo, so the Add screen says no instead.
    static func fits(model: [String: Any], settings: [String: Any]) -> Bool {
        let vision = model["vision_config"] as? [String: Any] ?? [:]
        func int(_ value: Any?) -> Int? { (value as? NSNumber)?.intValue }
        guard fits(settings), int(vision["image_size"]) == pieceSide, let patch = int(vision["patch_size"]), patch > 0,
              let scale = int(model["scale_factor"]), scale > 0 else { return false }
        let side = pieceSide / patch
        return side * side / (scale * scale) == 64
    }

    @concurrent func prepare(input: UserInput) async throws -> LMInput {
        guard case .chat(let messages) = input.prompt else { return try await base.prepare(input: input) }
        var tidy = input
        tidy.prompt = .chat(Self.onePicture(messages))
        return try await base.prepare(input: tidy)
    }

    /// The model takes one picture at a time, so only the latest stays. The
    /// marker for a picture, typed as words, would stand for one that is not there.
    static func onePicture(_ messages: [Chat.Message]) -> [Chat.Message] {
        let latest = messages.lastIndex { !$0.images.isEmpty }
        return messages.enumerated().map { index, message in
            var message = message
            if index != latest { message.images = [] }
            message.content = message.content.replacingOccurrences(of: "<image>", with: "image")
            return message
        }
    }

    /// Before a vision model loads. Safe to call again.
    static func register() async {
        for name in ["Idefics3Processor", "SmolVLMProcessor"] {
            await VLMProcessorTypeRegistry.shared.registerProcessorType(name) { try SmallVisionProcessor(settings: $0, tokenizer: $1) }
        }
    }
}
