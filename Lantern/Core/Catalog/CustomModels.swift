import Foundation
import MLXLLM
import MLXVLM
import Synchronization

/// Models a person added themselves from Hugging Face. Kept in one small JSON
/// file next to the downloaded weights, and joined to the built-in catalog so
/// the store, the gate and the engine treat them like any other entry.
nonisolated enum CustomModels {
    private static let cache = Mutex<[ModelEntry]?>(nil)

    static var file: URL {
        URL.applicationSupportDirectory.appending(path: "Models/custom-models.json")
    }

    static var entries: [ModelEntry] {
        cache.withLock { cached in
            if let cached { return cached }
            let loaded = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([ModelEntry].self, from: $0) }?
                .filter { CustomModelInspector.isValidName($0.id) } ?? []
            cached = loaded
            return loaded
        }
    }

    static func isCustom(_ entry: ModelEntry) -> Bool {
        entries.contains { $0.id == entry.id }
    }

    static func add(_ entry: ModelEntry) throws {
        try write(entries.filter { $0.id != entry.id } + [entry])
    }

    static func remove(_ entry: ModelEntry) throws {
        try write(entries.filter { $0.id != entry.id })
    }

    private static func write(_ list: [ModelEntry]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(list).write(to: file, options: .atomic)
        cache.withLock { $0 = list }
    }
}

nonisolated enum CustomModelError: LocalizedError {
    case badName
    case builtIn(String)
    case notMLX
    case unsupportedType(String)
    case tooManyParameters(Double)
    case closedTheApp(String)
    case unreadableConfig
    case unreadableTokenizer
    case addAgain(String)
    case notFound(String)

    var errorDescription: String? {
        switch self {
        case .badName:
            "Write it as owner/name, the way it appears on huggingface.co, for example mlx-community/gemma-3-1b-it-4bit."
        case .builtIn(let name):
            "\(name) is already in Lantern's list."
        case .notMLX:
            "This repository has no MLX weights. Lantern runs models in MLX format; most are published under mlx-community."
        case .unsupportedType(let type):
            "Lantern's MLX library cannot run \"\(type)\" models yet."
        case .tooManyParameters(let billions):
            String(format: "This model has about %.0f billion parameters. Lantern stops at 8 billion, above which a phone closes the app.", billions)
        case .closedTheApp(let name): "Lantern closed while using \(name) last time. It may be broken or too big for this \(Platform.device). Send again to give it another go, or pick another model under This \(Platform.product)."
        case .unreadableConfig:
            "The model's config.json could not be read."
        case .unreadableTokenizer: "Lantern cannot read how this model splits up words, so it will not load it."
        case .addAgain(let name): "\(name) was added before Lantern checked models this closely. Delete it, then add it again."
        case .notFound(let repo):
            "There is no public model called \(repo) on Hugging Face. Check the spelling; it may also be private."
        }
    }
}

/// Reads a Hugging Face repository and turns it into a catalog entry, with the
/// same memory arithmetic the built-in models were given by hand.
nonisolated enum CustomModelInspector {
    /// Weights up to this size are offered on 4 GB phones; the built-in 1B
    /// models sit at 0.7 to 0.9 GB.
    static let compactWeightLimit: Int64 = 1_000_000_000
    /// Up to this size on 6 GB phones, like Qwen2-VL 2B and Llama 3.2 3B.
    static let standardWeightLimit: Int64 = 2_200_000_000

    static func isValidName(_ repo: String) -> Bool {
        repo.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$"#, options: .regularExpression) != nil
    }

    /// Read the repository and check it can run here. Network: the model's
    /// public description and two small JSON files, the same requests a
    /// download starts with.
    static func inspect(_ repo: String, hub: HuggingFaceHub = HuggingFaceHub()) async throws -> ModelEntry {
        let repo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidName(repo) else { throw CustomModelError.badName }
        if let existing = ModelCatalog.builtIn.first(where: { $0.id.caseInsensitiveCompare(repo) == .orderedSame }) {
            throw CustomModelError.builtIn(existing.displayName)
        }
        let manifest: RemoteManifest
        do {
            manifest = try await hub.manifest(for: repo)
        } catch HubError.noWeights {
            throw CustomModelError.notMLX
        } catch HubError.httpStatus(let code, _) where code == 401 || code == 404 {
            // The hub answers 401 rather than 404 for a name that does not exist.
            throw CustomModelError.notFound(repo)
        }
        if manifest.gated { throw HubError.gated(repo) }
        let config = try await small(hub, repo, manifest, "config.json")
        guard let config else { throw CustomModelError.unreadableConfig }
        let tokenizerConfig = try? await small(hub, repo, manifest, "tokenizer_config.json")
        var entry = try entry(repo: repo, config: config, tokenizerConfig: tokenizerConfig ?? nil, manifest: manifest)
        // Read when a picture is sent, long after this screen.
        var pictures: [String: Any] = [:]
        for path in ["processor_config.json", "preprocessor_config.json"] {
            guard manifest.files.contains(where: { $0.path == path }) else { continue }
            // Read the way the loader reads it. One that cannot be checked is refused.
            guard let data = try await small(hub, repo, manifest, path), let settings = try? JSONSerialization.jsonObject(with: data, options: .json5Allowed) else {
                throw CustomModelError.unreadableConfig
            }
            try checkDivisors(settings)
            // Where both say something, the loader reads the second.
            pictures.merge(settings as? [String: Any] ?? [:]) { $1 }
        }
        let type = modelType(in: config) ?? "unknown"
        if ["idefics3", "smolvlm"].contains(type) {
            guard let model = try JSONSerialization.jsonObject(with: config) as? [String: Any],
                  SmallVisionProcessor.fits(model: model, settings: pictures) else { throw CustomModelError.unsupportedType(type) }
        }
        if entry.kind == .vision {
            guard await VLMTypeRegistry.shared.contains(type) else { throw CustomModelError.unsupportedType(type) }
        } else if !(await LLMTypeRegistry.shared.contains(type)) {
            // Some vision models only say so through the registry.
            guard await VLMTypeRegistry.shared.contains(type) else { throw CustomModelError.unsupportedType(type) }
            entry.kind = .vision
        }
        return entry
    }

    private static func small(_ hub: HuggingFaceHub, _ repo: String, _ manifest: RemoteManifest, _ path: String) async throws -> Data? {
        guard let file = manifest.files.first(where: { $0.path == path }), file.size < 32 << 20 else { return nil }
        let (data, response) = try await hub.session.data(from: hub.downloadURL(repo: repo, revision: manifest.revision, path: path))
        guard let http = response as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode) else { return nil }
        return data
    }

    static func modelType(in config: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: config) as? [String: Any])?["model_type"] as? String
    }

    /// The pure part, testable without a network.
    static func entry(repo: String, config: Data, tokenizerConfig: Data?, manifest: RemoteManifest) throws -> ModelEntry {
        guard let root = try JSONSerialization.jsonObject(with: config) as? [String: Any] else {
            throw CustomModelError.unreadableConfig
        }
        // Their loaders count layers and heads under other names than these checks do.
        if let type = root["model_type"] as? String, ["openelm", "lille-130m"].contains(type) { throw CustomModelError.unsupportedType(type) }
        // Vision models keep the language model's shape under text_config.
        let inner = root["text_config"] as? [String: Any]
        let shape = try Shape(inner ?? root, else: root)
        var kvBytesPerToken = shape.kvBytesPerToken
        // Two answers to the same question: the loader might believe the other
        // one. Some vision loaders do, so there the larger one counts.
        if let inner, root["num_hidden_layers"] != nil {
            if root["vision_config"] == nil {
                for key in ["num_hidden_layers", "num_attention_heads", "num_key_value_heads", "head_dim", "hidden_size", "vocab_size"] {
                    guard let value = inner[key] as? NSNumber else {
                        if root[key] != nil { throw CustomModelError.unreadableConfig }
                        continue
                    }
                    if (root[key] as? NSNumber)?.intValue != value.intValue { throw CustomModelError.unreadableConfig }
                }
            } else {
                // On its own numbers when it has them, as such a loader reads it.
                let outer = try Shape(root, else: root["num_attention_heads"] == nil ? inner : [:])
                kvBytesPerToken = max(kvBytesPerToken, outer.kvBytesPerToken)
            }
        }
        try checkDivisors(root)
        let weights = manifest.files.filter { $0.path.hasSuffix(".safetensors") }.reduce(Int64(0)) { $0 + $1.size }

        let quantization = root["quantization"] as? [String: Any] ?? root["quantization_config"] as? [String: Any]
        // Layers may differ. The smallest gives the most numbers, so count by that.
        let every = [quantization?["bits"]] + (quantization ?? [:]).values.map { ($0 as? [String: Any])?["bits"] }
        let declared = every.compactMap { ($0 as? NSNumber)?.doubleValue }
        let bits = declared.min() ?? 16
        guard declared.allSatisfy((1 ... 32).contains) else { throw CustomModelError.unreadableConfig }
        // Quantised weights carry a scale and bias per group, about half a bit more.
        let bitsPerWeight = bits < 16 ? bits + 0.5 : bits
        let billions = Double(weights) * 8 / bitsPerWeight / 1e9
        if billions > ModelCatalog.maximumParameterBillions { throw CustomModelError.tooManyParameters(billions) }

        let required: DeviceTier
        let comfortable: DeviceTier?
        switch weights {
        case ...compactWeightLimit: (required, comfortable) = (.compact, .standard)
        case ...standardWeightLimit: (required, comfortable) = (.standard, .pro)
        default: (required, comfortable) = (.pro, nil)
        }

        let eos = endTokens(config: root, tokenizerConfig: tokenizerConfig)

        let name = String(repo.split(separator: "/").last ?? Substring(repo))
        let isVision = root["vision_config"] != nil
        return ModelEntry(
            id: repo,
            displayName: name,
            family: (root["model_type"] as? String) ?? "custom",
            parameterBillions: (billions * 10).rounded() / 10,
            approximateBytes: manifest.totalBytes,
            kvBytesPerToken: kvBytesPerToken,
            requiredTier: required,
            comfortableTier: comfortable,
            extraEOSTokens: eos,
            contextWindow: shape.window,
            gated: false,
            kind: isVision ? .vision : .text,
            revision: manifest.revision)
    }

    /// The language model's numbers, from one place in the config, falling back
    /// to another. They come from whoever made the model and go into the memory
    /// sum, so numbers no real model has are refused rather than multiplied.
    private struct Shape {
        let window: Int
        let kvBytesPerToken: Int64

        init(_ first: [String: Any], else second: [String: Any]) throws {
            func int(_ key: String) -> Int? { (first[key] as? NSNumber)?.intValue ?? (second[key] as? NSNumber)?.intValue }
            guard let layers = int("num_hidden_layers"), let heads = int("num_attention_heads") else {
                throw CustomModelError.unreadableConfig
            }
            let kvHeads = int("num_key_value_heads") ?? heads
            // Some loaders ignore head_dim and divide, so the larger counts.
            let declared = int("head_dim"), divided = int("hidden_size").map { $0 / max(1, heads) }
            let headDim = declared == nil && divided == nil ? 128 : max(declared ?? 1, divided ?? 1)
            window = int("max_position_embeddings") ?? 4096
            guard (1 ... 512).contains(layers), (1 ... 1024).contains(heads), (1 ... 1024).contains(kvHeads),
                  (1 ... 8192).contains(declared ?? 1), (1 ... 8192).contains(headDim), (1 ... 100_000_000).contains(window),
                  (1 ... 10_000_000).contains(int("vocab_size") ?? 1), (1 ... 1_000_000).contains(int("hidden_size") ?? 1)
            else { throw CustomModelError.unreadableConfig }
            kvBytesPerToken = Int64(layers * kvHeads * headDim * 2 * 2)
        }
    }

    /// Loaders divide by these, and a zero there closes the app where nothing
    /// can catch it. Wherever in the file they sit.
    private static let divisors: Set<String> = [
        "num_attention_heads", "num_key_value_heads", "num_heads", "hidden_size", "embed_dim", "patch_size", "temporal_patch_size", "spatial_patch_size", "model_patch_size",
        "spatial_merge_size", "merge_size", "window_size", "image_size", "max_image_size", "crop_size", "size", "scale_factor", "pooling_kernel_size",
        "mm_tokens_per_image", "sliding_window_pattern", "_sliding_window_pattern", "full_attention_interval", "decoder_sparse_step",
        "moe_layer_freq", "attn_layer_period", "expert_layer_period", "downsample_factor", "encoder_patch_size",
    ]

    static func checkDivisors(_ value: Any, named name: String? = nil) throws {
        if let dictionary = value as? [String: Any] {
            try checkLists(dictionary)
            // Everything inside "size" is a size, whatever it is called.
            let inSize = name.map { ["size", "max_image_size", "crop_size"].contains($0) } ?? false
            for (key, value) in dictionary { try checkDivisors(value, named: inSize ? "size" : key) }
            func int(_ key: String) -> Int? { (dictionary[key] as? NSNumber)?.intValue }
            // Gemma 3 pools the picture down to this many tokens; a picture with
            // fewer patches than that pools by zero.
            if let tokens = int("mm_tokens_per_image"), let vision = dictionary["vision_config"] as? [String: Any],
               let image = (vision["image_size"] as? NSNumber)?.intValue, let patch = (vision["patch_size"] as? NSNumber)?.intValue,
               patch < 1 || Double(image / patch) < Double(tokens).squareRoot() {
                throw CustomModelError.unreadableConfig
            }
            // Qwen2.5-VL counts windows in merged patches: less than one is none.
            if let window = int("window_size"), let merge = int("spatial_merge_size") {
                for patch in [int("spatial_patch_size"), int("patch_size")].compactMap(\.self) where merge < 1 || patch < 1 || window / merge / patch < 1 {
                    throw CustomModelError.unreadableConfig
                }
            }
        } else if let list = value as? [Any] {
            for value in list { try checkDivisors(value, named: name) }
        } else if let name, divisors.contains(name), let number = value as? NSNumber {
            guard (0.000_001 ... 100_000_000).contains(number.doubleValue), name == "scale_factor" || number.doubleValue >= 1 else { throw CustomModelError.unreadableConfig }
        }
    }

    /// Lists the loaders read by position, and numbers they take as they come.
    private static func checkLists(_ dictionary: [String: Any]) throws {
        if let kinds = dictionary["layer_types"] as? [Any], let layers = dictionary["num_hidden_layers"] as? NSNumber, kinds.count < layers.intValue {
            throw CustomModelError.unreadableConfig
        }
        for key in ["rope_scaling", "rope_parameters"] {
            if let factor = (dictionary[key] as? [String: Any])?["factor"], !(factor is NSNumber) { throw CustomModelError.unreadableConfig }
        }
        for key in ["image_mean", "image_std"] {
            guard let value = dictionary[key], !(value is NSNull) else { continue }
            guard let numbers = value as? [NSNumber], numbers.count == 3 else { throw CustomModelError.unreadableConfig }
        }
        for (key, value) in dictionary {
            guard let number = value as? NSNumber else { continue }
            if ["min_pixels", "max_pixels"].contains(key), number.doubleValue < 1 { throw CustomModelError.unreadableConfig }
            if key.hasPrefix("num_") || key.hasSuffix("_layers"), number.doubleValue < 0 { throw CustomModelError.unreadableConfig }
        }
    }

    /// Markers that end a reply. Models declare one end token, but many end a
    /// chat turn with another that only their chat format uses: Gemma declares
    /// `<eos>` and ends turns with `<end_of_turn>`, and without it a reply runs
    /// to the length limit. So the declared ones are joined by any well-known
    /// end-of-turn marker the model's own token list contains.
    static let knownTurnEnds: Set<String> = [
        "<end_of_turn>", "<|im_end|>", "<|eot_id|>", "<|end|>", "<end_of_utterance>",
        "<|endoftext|>", "<|end_of_text|>", "<|return|>",
    ]

    static func endTokens(config: [String: Any], tokenizerConfig: Data?) -> Set<String> {
        var ends: Set<String> = []
        guard let tokenizerConfig,
              let tokenizer = try? JSONSerialization.jsonObject(with: tokenizerConfig) as? [String: Any] else { return ends }
        if let token = tokenizer["eos_token"] as? String { ends.insert(token) }
        if let token = (tokenizer["eos_token"] as? [String: Any])?["content"] as? String { ends.insert(token) }
        let decoder = tokenizer["added_tokens_decoder"] as? [String: [String: Any]] ?? [:]
        let special = Set(decoder.values.compactMap { $0["content"] as? String })
        ends.formUnion(knownTurnEnds.intersection(special))
        var ids: [Int] = []
        if let id = (config["eos_token_id"] as? NSNumber)?.intValue { ids.append(id) }
        if let list = config["eos_token_id"] as? [NSNumber] { ids += list.map(\.intValue) }
        for id in ids { if let token = decoder[String(id)]?["content"] as? String { ends.insert(token) } }
        return ends
    }

    /// Whether the working set fits what this device lets Lantern use right
    /// now. The catalog's own models were sized by hand; this is the same
    /// sum, applied before anything is added.
    static func fits(_ entry: ModelEntry, on report: DeviceReport) -> Verdict {
        let verdict = DeviceCapability.verdict(for: entry, report: report)
        if case .no = verdict { return verdict }
        let need = DeviceCapability.estimatedPeakBytes(for: entry, tier: report.tier)
        if report.availableMemory > 0, need > report.availableMemory {
            return .no(String(format: "Needs about %.1f GB while it runs; this %@ lets Lantern use about %.1f GB.",
                              Double(need) / 1e9, Platform.device, Double(report.availableMemory) / 1e9))
        }
        return verdict
    }
}
