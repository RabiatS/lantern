import Foundation
import Testing
@testable import Lantern

struct CustomModelTests {
    private func manifest(weights: Int64) -> RemoteManifest {
        RemoteManifest(repo: "someone/model", revision: "abc", gated: false, files: [
            RemoteFile(path: "config.json", size: 1_000, sha256: nil),
            RemoteFile(path: "model.safetensors", size: weights, sha256: "x"),
        ])
    }

    private func json(_ object: Any) throws -> Data { try JSONSerialization.data(withJSONObject: object) }

    @Test func namesMustLookLikeOwnerSlashName() {
        #expect(CustomModelInspector.isValidName("mlx-community/gemma-3-1b-it-4bit"))
        #expect(!CustomModelInspector.isValidName("gemma"))
        #expect(!CustomModelInspector.isValidName("a/b/c"))
        #expect(!CustomModelInspector.isValidName("not a name"))
    }

    @Test func aGemmaLikeModelIsSizedLikeTheBuiltInOnes() throws {
        let config = try json([
            "model_type": "gemma3_text", "num_hidden_layers": 26, "num_attention_heads": 4,
            "num_key_value_heads": 1, "head_dim": 256, "max_position_embeddings": 32768,
            "eos_token_id": 1, "quantization": ["bits": 4, "group_size": 64],
        ])
        let tokenizer = try json([
            "eos_token": "<eos>",
            "added_tokens_decoder": ["1": ["content": "<eos>"], "106": ["content": "<end_of_turn>"]],
        ])
        let entry = try CustomModelInspector.entry(
            repo: "mlx-community/gemma-3-1b-it-4bit", config: config, tokenizerConfig: tokenizer,
            manifest: manifest(weights: 732_000_000))
        #expect(entry.kvBytesPerToken == 26 * 1 * 256 * 2 * 2)
        #expect(entry.requiredTier == .compact)
        #expect(entry.kind == .text)
        #expect(entry.extraEOSTokens == ["<eos>", "<end_of_turn>"])
        #expect(entry.parameterBillions > 1.2 && entry.parameterBillions < 1.4)
    }

    @Test func visionModelsReadTheTextConfigAndBigOnesAreRefused() throws {
        let vision = try json([
            "model_type": "qwen2_vl", "vision_config": ["depth": 32],
            "text_config": ["num_hidden_layers": 28, "num_attention_heads": 12, "num_key_value_heads": 2, "hidden_size": 1536],
            "quantization": ["bits": 4],
        ])
        let entry = try CustomModelInspector.entry(repo: "a/vl", config: vision, tokenizerConfig: nil, manifest: manifest(weights: 1_250_000_000))
        #expect(entry.kind == .vision)
        #expect(entry.kvBytesPerToken == 28 * 2 * 128 * 2 * 2)
        #expect(entry.requiredTier == .standard)

        let big = try json(["model_type": "llama", "num_hidden_layers": 80, "num_attention_heads": 64, "quantization": ["bits": 4]])
        #expect(throws: CustomModelError.self) {
            try CustomModelInspector.entry(repo: "a/big", config: big, tokenizerConfig: nil, manifest: manifest(weights: 40_000_000_000))
        }
    }

    private func entry(_ config: [String: Any]) throws -> ModelEntry {
        try CustomModelInspector.entry(repo: "a/b", config: json(config), tokenizerConfig: nil, manifest: manifest(weights: 500_000_000))
    }

    @Test func configsThatWouldCloseTheAppAreRefused() throws {
        let good: [String: Any] = ["model_type": "llama", "num_hidden_layers": 2, "num_attention_heads": 4, "hidden_size": 512, "quantization": ["bits": 4]]
        _ = try entry(good.merging(["layer_types": ["a", "b"], "rope_scaling": ["factor": 8.0]]) { $1 })
        let bad: [[String: Any]] = [
            ["layer_types": ["full_attention"]], ["rope_scaling": ["factor": "eight"]], ["num_experts": -1],
            ["model_type": "openelm", "num_transformer_layers": 36], ["text_config": ["num_attention_heads": 4]],
        ]
        for change in bad {
            #expect(throws: CustomModelError.self, "\(change)") { try entry(good.merging(change) { $1 }) }
        }
        for picture in [["image_mean": [Double]()], ["image_std": [0.5]], ["min_pixels": 0]] as [[String: Any]] {
            #expect(throws: CustomModelError.self) { try CustomModelInspector.checkDivisors(picture) }
        }
        try CustomModelInspector.checkDivisors(["image_mean": [0.5, 0.5, 0.5], "min_pixels": 3136])
    }

    @Test func aTokenizerTheLibraryCannotReadIsRefused() throws {
        #expect(TransformersTokenizerLoader.canDecode(try json(["decoder": ["type": "ByteLevel"]])))
        #expect(TransformersTokenizerLoader.canDecode(try json(["decoder": ["type": "Sequence", "decoders": [["type": "Fuse"]]]])))
        #expect(!TransformersTokenizerLoader.canDecode(try json(["decoder": ["type": "CTC"]])))
        #expect(!TransformersTokenizerLoader.canDecode(try json(["decoder": ["type": "Sequence", "decoders": [["type": "CTC"]]]])))
    }

    @Test func weightsMustBeAsLargeAsTheySay() throws {
        func tensor(_ shape: [Int], _ from: Int, _ to: Int) -> [String: Any] { ["dtype": "F16", "shape": shape, "data_offsets": [from, to]] }
        try WeightsHeader.check(header: json(["a": tensor([2, 4], 0, 16), "b": tensor([4], 16, 24), "__metadata__": ["format": "mlx"]]), dataSize: 24)
        for bad in [["a": tensor([2, 4], 0, 16), "b": tensor([2, 4], 0, 16)], ["a": tensor([200, 4], 0, 16)], ["a": tensor([2, 4], 16, 32)], ["a": tensor([Int.max, 4], 0, 16)]] {
            #expect(throws: ModelStoreError.self) { try WeightsHeader.check(header: json(bad), dataSize: 24) }
        }
        let twice = Data(#"{"a":{"dtype":"F16","shape":[9000,4],"shape":[2,4],"data_offsets":[0,16]}}"#.utf8)
        #expect(throws: ModelStoreError.self) { try WeightsHeader.check(header: twice, dataSize: 24) }
    }

    @Test func twoSpellingsOfOneFileAreRefused() throws {
        let tree = try json([["type": "file", "path": "Config.json", "size": 5], ["type": "file", "path": "config.json", "size": 5]])
        #expect(throws: HubError.self) { try HuggingFaceHub.parseTree(tree) }
    }

    @Test func aLongChatIsCutToFitApplesModel() {
        let chat = (0 ..< 40).flatMap { [ChatMessage(role: .user, text: "Question \($0)"), ChatMessage(role: .assistant, text: String(repeating: "word ", count: 120))] }
        let kept = AppleEngine.recent(chat, besides: "Be brief.")
        #expect(kept.count < chat.count && kept.count > 4)
        #expect(kept.first?.role == .user && kept.last?.text == chat.last?.text)
        #expect(AppleEngine.recent(Array(chat.prefix(4)), besides: "").count == 4)
        let long = [ChatMessage(role: .user, text: "Write a story"), ChatMessage(role: .assistant, text: String(repeating: "word ", count: 3000))]
        #expect(AppleEngine.recent(long, besides: "").count == 2)
    }
}
