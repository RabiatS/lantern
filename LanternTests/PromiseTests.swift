import CoreGraphics
import Foundation
import Testing
@testable import Lantern

/// What the app promises about privacy, and what it does with files and numbers
/// written by strangers. Each of these was a gap once.
@MainActor
struct PromiseTests {
    private func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: "promise-\(UUID().uuidString)", directoryHint: .isDirectory) }

    private func picture() -> CGImage {
        CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
    }

    @Test func picturesGoWithTheirChatWhileTheAppStaysOpen() throws {
        let root = folder(); defer { try? FileManager.default.removeItem(at: root) }
        let chats = ConversationStore(directory: root.appending(path: "c")), images = ImageStore(directory: root.appending(path: "i"))
        let old = try images.save(picture()), kept = try images.save(picture())
        for (name, days) in [(old, 6.5), (kept, 1.0)] {
            var chat = Conversation(modelId: ModelCatalog.defaultEntry.id)
            chat.messages = [ChatMessage(role: .user, text: "look", imageName: name)]
            chat.updatedAt = Date(timeIntervalSinceNow: -days * 86_400)
            try chats.save(chat)
        }
        let app = AppState(store: ModelStore(root: root.appending(path: "m")), conversations: chats, images: images)
        #expect(app.history.count == 2)
        app.deleteExpired(now: Date(timeIntervalSinceNow: 86_400))
        #expect(app.history.count == 1)
        #expect(images.load(old) == nil)
        #expect(images.load(kept) != nil)
    }

    @Test func aChatThatCannotBeReadStillGoes() throws {
        let root = folder(); defer { try? FileManager.default.removeItem(at: root) }
        let chats = ConversationStore(directory: root)
        let file = root.appending(path: "broken.json")
        try Data("not a chat".utf8).write(to: file)
        #expect(chats.purgeExpired() == 0)
        #expect(chats.purgeExpired(now: Date(timeIntervalSinceNow: 8 * 86_400)) == 1)
        try Data("not a chat".utf8).write(to: file)
        chats.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test(arguments: ["[Read more](https://example.com/?q=my%20name)", "[call](tel:123)", "<https://example.com/x>", "![a](https://example.com/a.png)"])
    func nothingInAReplyOpens(_ reply: String) {
        let words = MarkdownLite.attributed(reply)
        #expect(words.runs.allSatisfy { $0.link == nil && $0.imageURL == nil })
        #expect(!words.characters.isEmpty)
    }

    @Test(arguments: ["../../About/about-you.json", "/etc/x.json", "a/../../b.json", "..\\\\x.json"])
    func aFileListCannotLeaveTheFolder(_ path: String) {
        let tree = Data("[{\"type\":\"file\",\"size\":3,\"path\":\"\(path)\"}]".utf8)
        #expect(throws: HubError.self) { try HuggingFaceHub.parseTree(tree) }
        #expect(!HuggingFaceHub.isInside(path))
    }

    @Test func aRepositoryCannotWriteOurRecordOrSillySizes() throws {
        #expect(try HuggingFaceHub.parseTree(Data(#"[{"type":"file","size":3,"path":"Install.json"},{"type":"file","size":3,"path":".cache/a.json"}]"#.utf8)).isEmpty)
        for size in ["-1", "9223372036854775807"] {
            #expect(throws: HubError.self) { try HuggingFaceHub.parseTree(Data("[{\"type\":\"file\",\"size\":\(size),\"path\":\"a.json\"}]".utf8)) }
        }
        let root = folder(); defer { try? FileManager.default.removeItem(at: root) }
        let entry = ModelCatalog.defaultEntry, home = root.appending(path: entry.folderName)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try JSONEncoder().encode(InstalledModel(entryId: "x", revision: "", files: [], totalBytes: .max, installedAt: Date())).write(to: home.appending(path: "install.json"))
        #expect(ModelStore(root: root).installedModel(for: entry) == nil)
    }

    @Test(arguments: [
        #""num_hidden_layers":4294967296,"num_attention_heads":1,"num_key_value_heads":4294967296,"head_dim":1"#,
        #""num_hidden_layers":1,"num_attention_heads":1,"num_key_value_heads":-250000,"head_dim":1"#,
        #""num_hidden_layers":28,"num_attention_heads":12,"hidden_size":1536,"quantization":{"bits":1000}"#,
        #""num_hidden_layers":28,"num_attention_heads":12,"hidden_size":1536,"quantization":{"bits":-1}"#,
        #""num_hidden_layers":28,"num_attention_heads":0,"hidden_size":1536"#,
        #""num_hidden_layers":80,"num_attention_heads":64,"hidden_size":8192,"text_config":{"num_hidden_layers":1,"num_attention_heads":1,"head_dim":1}"#,
        #""num_hidden_layers":80,"num_attention_heads":64,"hidden_size":8192,"text_config":{"num_key_value_heads":1,"head_dim":1}"#,
        #""num_hidden_layers":28,"num_attention_heads":12,"hidden_size":1536,"quantization":{"bits":32,"a":{"bits":0}}"#,
    ]) func impossibleModelsAreRefusedNotMultiplied(_ config: String) {
        let manifest = RemoteManifest(repo: "a/b", revision: "r", gated: false, files: [RemoteFile(path: "model.safetensors", size: 800_000_000, sha256: "x")])
        #expect(throws: CustomModelError.self) {
            try CustomModelInspector.entry(repo: "a/b", config: Data("{\(config)}".utf8), tokenizerConfig: nil, manifest: manifest)
        }
    }

    @Test(arguments: [#""num_heads":0,"patch_size":14"#, #""num_heads":16,"patch_size":-1"#, #""num_attention_heads":8,"image_size":[224,0]"#])
    func aZeroInThePictureHalfIsRefused(_ vision: String) {
        #expect(throws: CustomModelError.self) { try visionEntry(vision: vision, inner: "") }
    }

    @Test func aPictureModelIsMeasuredByItsLargerNumbers() throws {
        let vision = #""num_heads":16,"patch_size":14,"image_size":896,"depth":32"#
        let honest = try visionEntry(vision: vision, inner: "")
        let hidden = try visionEntry(vision: vision, inner: #","text_config":{"num_hidden_layers":1,"num_attention_heads":1,"num_key_value_heads":1,"head_dim":1}"#)
        #expect(hidden.kvBytesPerToken == honest.kvBytesPerToken && honest.kind == .vision)
        #expect(throws: CustomModelError.self) { try visionEntry(vision: vision, inner: #","text_config":{"num_attention_heads":0}"#) }
    }

    private func visionEntry(vision: String, inner: String) throws -> ModelEntry {
        let config = #"{"num_hidden_layers":28,"num_attention_heads":12,"num_key_value_heads":2,"hidden_size":1536,"vision_config":{\#(vision)}\#(inner)}"#
        return try CustomModelInspector.entry(
            repo: "a/b", config: Data(config.utf8), tokenizerConfig: nil,
            manifest: RemoteManifest(repo: "a/b", revision: "r", gated: false, files: [RemoteFile(path: "model.safetensors", size: 800_000_000, sha256: "x")]))
    }

    @Test func aHeadSizeTheLoaderIgnoresDoesNotShrinkTheSum() throws {
        let vision = #""num_heads":16,"patch_size":14"#
        #expect(try visionEntry(vision: vision, inner: #","head_dim":1"#).kvBytesPerToken == visionEntry(vision: vision, inner: "").kvBytesPerToken)
    }

    @Test(arguments: [
        #"{"patch_size":0}"#, #"{"image_processor":{"merge_size":0}}"#, #"{"size":{"longest_edge":0}}"#, #"{"mm_tokens_per_image":0}"#, #"{"text_config":{"sliding_window_pattern":0}}"#,
        #"{"scale_factor":0}"#, #"{"mm_tokens_per_image":256,"vision_config":{"image_size":14,"patch_size":14}}"#, #"{"full_attention_interval":0}"#, #"{"vision_config":{"window_size":28,"spatial_merge_size":4,"spatial_patch_size":1,"patch_size":14}}"#, #"{"vision_config":{"window_size":1,"spatial_merge_size":2,"patch_size":14}}"#,
    ]) func settingsThatWouldCloseTheAppAreRefused(_ settings: String) throws {
        let value = try JSONSerialization.jsonObject(with: Data(settings.utf8))
        #expect(throws: CustomModelError.self) { try CustomModelInspector.checkDivisors(value) }
    }

    @Test func ordinarySettingsPass() throws {
        let settings = #"{"mm_tokens_per_image":256,"do_resize":false,"chunk_size_feed_forward":0,"no_repeat_ngram_size":0,"sliding_window":null,"rescale_factor":0.0039,"size":{"height":224,"width":224},"vision_config":{"window_size":112,"spatial_merge_size":2,"patch_size":14,"image_size":896}}"#
        try CustomModelInspector.checkDivisors(JSONSerialization.jsonObject(with: Data(settings.utf8)))
    }

    @Test func filesOfAnEarlierVersionGo() throws {
        let root = folder(); defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        try fm.createDirectory(at: root.appending(path: "sub"), withIntermediateDirectories: true)
        for name in ["model.safetensors", "model.safetensors.verified", "model-00001-of-00002.safetensors", "sub/a.json", "sub/old.json", "install.json"] { try Data("x".utf8).write(to: root.appending(path: name)) }
        try ModelStore.removeOthers(than: ["model.safetensors", "sub/a.json"], in: root)
        let left = try fm.subpathsOfDirectory(atPath: root.path).sorted()
        #expect(left == ["install.json", "model.safetensors", "model.safetensors.verified", "sub", "sub/a.json"])
    }

    @Test func aModelThatClosedTheAppIsNotTriedAgainWithoutAWord() throws {
        let root = folder(); defer { try? FileManager.default.removeItem(at: root) }
        let suite = "trial-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(store: ModelStore(root: root), conversations: ConversationStore(directory: root), images: ImageStore(directory: root))
        try app.beginTrial(defaults: defaults)
        try app.beginTrial(defaults: defaults)  // One of ours is never held back.
        app.selectedEntry = try CustomModelInspector.entry(
            repo: "a/b", config: Data(#"{"num_hidden_layers":2,"num_attention_heads":2,"hidden_size":64}"#.utf8), tokenizerConfig: nil,
            manifest: RemoteManifest(repo: "a/b", revision: "r", gated: false, files: [RemoteFile(path: "model.safetensors", size: 1000, sha256: "x")]))
        guard !app.usingApple else { return }
        try app.beginTrial(defaults: defaults)
        app.endTrial(defaults: defaults)
        try app.beginTrial(defaults: defaults)
        #expect(throws: CustomModelError.self) { try app.beginTrial(defaults: defaults) }
        try app.beginTrial(defaults: defaults)
    }

    @Test func everyBuiltInModelIsOneExactVersion() {
        #expect(ModelCatalog.builtIn.allSatisfy { $0.revision?.count == 40 })
    }

    @Test func theOldDrawingModelIsClearedAndNothingElse() throws {
        let support = folder(), files = FileManager.default
        for name in ["PictureModel/models", "Models"] {
            try files.createDirectory(at: support.appending(path: name), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: support.appending(path: name + "/file"))
        }
        AppState.removeDrawingModel(in: support)
        #expect(!files.fileExists(atPath: support.appending(path: "PictureModel").path))
        #expect(files.fileExists(atPath: support.appending(path: "Models/file").path))
    }

    @Test func aStoredPictureNameCannotPointElsewhere() {
        let images = ImageStore(directory: folder())
        for name in ["..", "../Conversations/x.json", "a.jpg", ""] { #expect(images.url(for: name).lastPathComponent == "missing.jpg") }
        let own = UUID().uuidString + ".jpg"
        #expect(images.url(for: own).lastPathComponent == own)
    }

}
