import CoreGraphics
import Foundation
import Observation

/// The one object the UI talks to. Wires the device gate, the store, the engine
/// and the memory monitor together and holds the conversation being viewed.
@Observable
final class AppState {
    let store: ModelStore
    let engine = InferenceEngine()
    let apple = AppleEngine()
    /// Whether Apple's model can be used here, read at launch and on foreground.
    private(set) var appleStatus = AppleIntelligence.status()
    /// Who answers. Persisted. Falls back to the Lantern model if Apple's is unavailable.
    var backend: BackendKind = BackendKind(rawValue: UserDefaults.standard.string(forKey: "lantern.backend") ?? "") ?? .lantern {
        didSet {
            UserDefaults.standard.set(backend.rawValue, forKey: "lantern.backend")
            resetEngineConversation()
        }
    }
    var usingApple: Bool { backend == .apple && appleStatus.isAvailable }
    /// The last benchmark per backend, for the side by side.
    private(set) var benchmarks: [BackendKind: BenchmarkReport] = [:]
    let pressure = MemoryPressureMonitor()
    let hangs = HangMonitor()
    let impact = Impact()
    let profile = Profile()
    let voices = BundleStore(NaturalVoice.bundle, root: .applicationSupportDirectory.appending(path: "Voices", directoryHint: .isDirectory))
    let speaker = Speaker()
    /// The "did you know" line for the current empty chat. Re-rolled per new chat.
    private(set) var fact = Facts.random()
    private let conversations: ConversationStore
    let images: ImageStore
    /// The picture waiting in the composer, if any.
    var pendingImage: CGImage?
    let pictures = BundleStore(PictureModel.bundle, root: .applicationSupportDirectory.appending(path: "PictureModel", directoryHint: .isDirectory))
    let maker = PictureMaker()
    /// "Step 2 of 4" while a picture is being drawn.
    private(set) var pictureProgress: String?
    private var drawing: Task<Void, Never>?
    private var compaction: Task<Void, Never>?
    /// About you changed while a reply was being written.
    private var profileIsStale = false

    private(set) var device: DeviceReport
    private(set) var engineState: InferenceEngine.State = .empty
    private(set) var history: [Conversation] = []
    var current: Conversation
    var selectedEntry: ModelEntry
    private(set) var isGenerating = false {
        didSet {
            // Watching for stalls wakes the processor many times a second, so
            // only while there is work that could cause one.
            if isGenerating { hangs.start() } else { hangs.stop() }
        }
    }
    private(set) var lastError: String?
    /// Set when memory pressure unloaded the model. Cleared on the next reload.
    private(set) var unloadedByPressure = false
    /// The instrument readout while a reply streams: tokens so far, rate, memory.
    private(set) var live: LiveStats?
    /// The reply being written, kept apart from `current.messages` so that each
    /// token re-renders one row instead of the whole list.
    private(set) var streamingText: String?
    private(set) var streamingMessageId: UUID?
    /// Seconds the last weight load took, reported with benchmarks.
    private(set) var lastLoadSeconds: Double = 0
    /// Who is answering in the chat on screen. Starts as anything-goes: the home
    /// screen is one tap from every helper, and each chat remembers its own.
    var persona: Persona = .general {
        didSet { resetEngineConversation() }
    }
    /// Writing speed through the current or last reply, two readings a second.
    private(set) var speedTrace: [Double] = []
    /// The last finished reply's numbers, for the device screen.
    private(set) var lastStats: GenerationStats?
    /// The Mac's side panel of live readings.
    var showsReadings = false
    private(set) var benchmarkProgress: String?
    private(set) var lastBenchmark: BenchmarkReport?
    /// How full the context window is, refreshed after every turn.
    private(set) var context: ContextUsage?
    private(set) var isCompacting = false

    /// Anything that has the model's attention: a reply, a benchmark, a compaction.
    var isBusy: Bool { isGenerating || benchmark != nil || isCompacting || drawing != nil }

    var canMakePictures: Bool { pictures.isInstalled && PictureModel.verdict(report: device).allowsDownload }

    /// Draw a picture from the text and drop it into the chat as a reply.
    func makePicture(_ text: String) {
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isBusy, canMakePictures else { return }
        lastError = nil
        current.messages.append(ChatMessage(role: .user, text: "Draw: \(prompt)"))
        persist()
        pictureProgress = "Loading the picture model"
        let chat = current.id
        let root = pictures.root
        let tier = device.tier
        drawing = Task {
            defer {
                drawing = nil
                pictureProgress = nil
            }
            do {
                // The chat model steps aside so the picture model has the memory.
                await speaker.forgetNaturalVoice()
                await engine.unload()
                await syncEngineState()
                for try await event in await maker.make(prompt: prompt, root: root, tier: tier) {
                    switch event {
                    case .step(let index, let total):
                        pictureProgress = "Drawing, step \(index) of \(total)"
                    case .decoding:
                        pictureProgress = "Finishing the picture"
                    case .done(let image, let seconds):
                        // The chat it was for may be gone by now.
                        guard !Task.isCancelled, current.id == chat else { return }
                        let name = try images.save(image)
                        current.messages.append(ChatMessage(
                            role: .assistant,
                            text: String(format: "Drawn on this \(Platform.device) in %.0f seconds.", seconds),
                            imageName: name))
                        persist()
                    }
                }
            } catch is CancellationError {
            } catch {
                lastError = "The picture could not be drawn: \(error.localizedDescription)"
            }
        }
    }

    func getPictureModel() {
        pictures.wifiOnly = store.wifiOnly
        pictures.install()
    }

    func getNaturalVoices() {
        voices.wifiOnly = store.wifiOnly
        // Whoever asks for these wants to hear them.
        speaker.chosenVoice = nil
        voices.install()
    }

    func stopDrawing() {
        drawing?.cancel()
    }

    /// The welcome screen shows until a model is on the phone and the person
    /// has tapped Start once. Deleting every model brings it back.
    private var welcomed = UserDefaults.standard.bool(forKey: "lantern.welcomed")
    var showWelcome: Bool { !isPreview && (!welcomed || (store.installedEntries.isEmpty && !usingApple && !guidesOnly)) }

    /// No model runs on this chip. The written guides and the phrases still do.
    var guidesOnly: Bool { !usingApple && (!device.hasMetal || !device.hasAppleGPU || device.tier == .unsupported) }

    /// Who writes the replies right now.
    var writer: AboutItself.Writer {
        usingApple ? .apple : guidesOnly ? .guides : .model(selectedEntry)
    }

    /// The model in a few words, for under a title: what it is good for, then
    /// its name. Nil where no model runs.
    var writerName: String? {
        switch writer {
        case .guides: nil
        case .apple: "Apple Intelligence"
        case .model(let entry): entry.job == entry.displayName ? entry.displayName : "\(entry.job), \(entry.displayName)"
        }
    }

    /// Nothing asked yet and no helper picked: the lantern has the screen.
    var isHome: Bool { current.messages.isEmpty && persona == .general }

    /// Questions to tap. Without a model, only ones that have an answer.
    func starters(for persona: Persona) -> [String] {
        guard guidesOnly, persona.guide == nil else { return persona.starters }
        return persona.starters.filter { Phrasebook.answer(to: $0, travelling: persona == .travel) != nil }
    }

    /// What the lantern should be showing right now.
    var light: LanternLight {
        if isGenerating { return .bright }
        if let part = downloadPart(of: selectedEntry) { return .filling(part) }
        return readyForOffline ? .resting : .unlit
    }

    /// How much of a model has arrived, or nil when it is not downloading.
    func downloadPart(of entry: ModelEntry) -> Double? {
        switch store.status(for: entry) {
        case .fetchingManifest: 0
        case .downloading(let written, let total, _): total > 0 ? Double(written) / Double(total) : 0
        case .waitingForNetwork: 0
        case .verifying: 1
        default: nil
        }
    }

    /// `--preview` on the command line seeds a sample chat so the screens can be
    /// looked at in the simulator, where no model can run.
    let isPreview = LaunchArguments.has("preview")

    func finishWelcome() {
        welcomed = true
        UserDefaults.standard.set(true, forKey: "lantern.welcomed")
    }

    private var reply: Task<Void, Never>?
    private var benchmark: Task<Void, Never>?
    /// The bundled guides, built once off the main actor. A send waits for
    /// them: the first question after opening may be the urgent one, and it
    /// must not go out without its guide.
    private let library = Task.detached(priority: .userInitiated) { GuideLibrary() }

    /// The same guides, for the screen to show in their own words.
    private(set) var guides: GuideLibrary?

    init(store: ModelStore = ModelStore(), conversations: ConversationStore = ConversationStore(), images: ImageStore = ImageStore()) {
        self.images = images
        self.store = store
        self.conversations = conversations
        self.device = DeviceCapability.current()
        let entry = Self.rememberedEntry() ?? ModelCatalog.defaultEntry
        self.selectedEntry = entry
        self.current = Conversation(modelId: entry.id)
        ScreenGate.shared.watch()
        speaker.naturalFolder = { [voices] in voices.isInstalled ? voices.directory : nil }
        speaker.isModelBusy = { [weak self] in self?.isBusy ?? false }
        conversations.purgeExpired()
        self.history = conversations.loadAll()
        self.lastStats = self.history.first?.messages.last { $0.stats != nil }?.stats
        images.purge(keeping: Set(self.history.flatMap { $0.messages.compactMap(\.imageName) }))
        if isPreview { seedPreview() }
        wirePressure()
        pressure.start()
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3600))
                guard let self else { return }
                self.deleteExpired()
            }
        }
        hangs.context = { [weak self] in
            guard let self else { return ("", false, false) }
            return ("\(self.engineState)", self.isGenerating, self.isCompacting)
        }
        #if DEBUG
        EngineProbe.runIfRequested(app: self)
        #endif
        Task { [weak self, library] in
            let ready = await library.value
            self?.guides = ready
        }
    }

    /// Whose guide a reply came from. A first aid page can open while traveling.
    func helper(for message: ChatMessage) -> Persona {
        persona.guide == nil && message.sources != nil ? .firstAid : persona
    }

    /// The passages a reply was written from, best match first.
    func passages(for message: ChatMessage) -> [Passage] {
        guard let guide = helper(for: message).guide, let guides, let titles = message.sources else { return [] }
        let all = guidesOnly ? Guide.allCases.flatMap { guides.passages(in: $0) } : guides.passages(in: guide)
        return titles.compactMap { title in all.first { $0.title == title } }
    }

    #if DEBUG
    private func seedPreview() {
        #if targetEnvironment(simulator)
        // The simulator cannot report a real phone, so App Store screenshots use
        // a stand-in 12 GB iPhone. On a real device or a Mac the live reading stays.
        device = DeviceReport(
            physicalMemory: 12_294_000_000, availableMemory: 6_388_000_000, freeDisk: 729 << 30,
            hasMetal: true, isSimulator: false, tier: .pro, thermalState: .nominal,
            gpuName: "Apple A19 Pro GPU", gpuFamily: "Apple 10", hardwareModel: "iPhone18,1")
        #endif
        appleStatus = .available
        showsReadings = LaunchArguments.has("readings")
        store.seedPreviewInstalled([ModelCatalog.llama3_2_1B, ModelCatalog.qwen2VL2B])
        selectedEntry = ModelCatalog.llama3_2_1B
        switch LaunchArguments.value(for: "screen") {
        case "download": store.seedPreviewDownload(ModelCatalog.llama3_2_1B, part: 0.41)
        case "device": store.seedPreviewDownload(ModelCatalog.llama3_2_3B, part: 0.41)
        case "pick": store.seedPreviewInstalled([ModelCatalog.qwen2VL2B]); store.seedPreviewMissing(ModelCatalog.llama3_2_1B)
        default: break
        }
        impact.seedPreview(replies: 214, tokens: 18_930, seconds: 480, characters: 96_400)
        var chat = Conversation(modelId: ModelCatalog.qwen2_5_1_5B.id)
        chat.messages = [
            ChatMessage(role: .user, text: "Someone has a deep cut on their hand that will not stop bleeding."),
            ChatMessage(role: .assistant, text: "1. Press hard, directly on the cut. Use a clean cloth.\n2. Do not lift it to look. Add more cloth on top.\n3. Keep pressing for ten minutes. Raise the hand.\n4. Watch for signs of shock. Pale, cold or faint.\n\nIs the cloth soaking through?",
                        stats: GenerationStats(promptTokens: 412, generatedTokens: 78, tokensPerSecond: 39.6, promptSeconds: 0.31, timeToFirstToken: 0.38),
                        sources: ["Severe bleeding", "Shock"]),
        ]
        chat.refreshTitle()
        chat.persona = .firstAid
        history = [chat] + Self.previewHistory
        lastStats = chat.messages.last?.stats
        // At the pace replies are held to, see `WritingPace`.
        speedTrace = [6, 14, 29, 37, 39, 40, 39, 40, 40, 39, 40, 40, 39, 40, 40, 40, 39, 40, 40, 40]
        switch LaunchArguments.value(for: "scene") {
        case "chat":
            current = chat
            persona = .firstAid
        case "writing":
            var open = chat
            let reply = ChatMessage(role: .assistant, text: "", sources: ["Severe bleeding"])
            open.messages[1] = reply
            current = open
            persona = .firstAid
            isGenerating = true
            streamingMessageId = reply.id
            streamingText = "1. Press hard, directly on the cut. Use a clean cloth.\n2. Do not lift it to look. Add more cloth"
        case "long":
            // A reply taller than the page, still being written.
            let reply = ChatMessage(role: .assistant, text: "")
            current.messages = [ChatMessage(role: .user, text: "Write a long story about a lighthouse keeper."), reply]
            isGenerating = true
            streamingMessageId = reply.id
            streamingText = Array(repeating: "Edmund's wife, Sarah, would watch over the cottage while he was at the lighthouse. She was a kind woman, with a gentle heart, and she would often sit by the fire, reading a book or knitting.", count: 9).joined(separator: "\n\n")
        case "photo":
            current = Self.previewHistory[0]
            persona = .roadside
        case "helper":
            persona = .outdoors
        case "packing":
            current = Self.previewPacking
            persona = .dayOut
            history = [current] + Self.previewHistory
        case "phrases":
            let question = "How do I say I am allergic to nuts in Italian?"
            let answer = Phrasebook.answer(to: question, travelling: true)
            var phrases = ChatMessage(role: .assistant, text: answer?.text ?? "")
            phrases.phrases = answer?.lines
            current.messages = [ChatMessage(role: .user, text: question), phrases]
            persona = .travel
        case "tire":
            // The guide's own page, as `send` shows it.
            let page = GuideLibrary().passages(in: .roadside).first { $0.title == "Flat tire" }
            var tyre = Conversation(modelId: selectedEntry.id, messages: [
                ChatMessage(role: .user, text: "I have a flat tire. What do I do?"),
                ChatMessage(role: .assistant, text: ReplyBlocks.numbered(fromGuide: page?.text ?? ""), sources: ["Flat tire"]),
            ])
            tyre.persona = .roadside
            tyre.refreshTitle()
            current = tyre
            persona = .roadside
            history = [tyre] + Self.previewHistory
        default: break
        }
        context = ContextUsage(tokens: 1_204, limit: 8_192)
        live = LiveStats(tokens: 44, elapsed: 1.1, tokensPerSecond: 40.0,
                         memory: MemorySnapshot(mlxActive: 760_000_000, mlxCache: 0, mlxPeak: 790_000_000,
                                                available: 6_100_000_000, thermalState: LaunchArguments.has("hot") ? .serious : .nominal))
    }

    /// Ask, write and finish without a model, for the layout tests. The steps
    /// change the same state in the same order as `send`.
    func seedPreviewAsk(_ question: String) {
        let reply = ChatMessage(role: .assistant, text: "")
        current.messages.append(ChatMessage(role: .user, text: question))
        current.messages.append(reply)
        isGenerating = true
        streamingMessageId = reply.id
        streamingText = ""
    }

    func seedPreviewWriting(_ text: String) {
        if streamingMessageId == nil { seedPreviewAsk("Explain it more simply") }
        streamingText = text
        live = LiveStats(tokens: text.count / 4, elapsed: 1, tokensPerSecond: 38,
                         memory: MemorySnapshot(mlxActive: 0, mlxCache: 0, mlxPeak: 0, available: 0, thermalState: .nominal))
    }

    func seedPreviewFinish() {
        guard let id = streamingMessageId, let text = streamingText else { return }
        update(id) {
            $0.text = text
            $0.stats = GenerationStats(promptTokens: 1, generatedTokens: 1, tokensPerSecond: 38, promptSeconds: 0, timeToFirstToken: 0)
        }
        isGenerating = false
        live = nil
        streamingText = nil
        streamingMessageId = nil
    }

    /// A reply Llama 3.2 1B wrote in the app on 27 Dec 2026, kept as it came.
    /// App Store pictures show what the app does, not what we wish it said.
    private static let previewPacking: Conversation = {
        let reply = "Here's a list for a weekend by the sea:\n\n* Clothing:\n\t+ 3 tops\n\t+ 2 bottoms\n\t+ 1 dress\n\t+ Undergarments and socks\n\t+ Comfortable shoes\n\t+ Lightweight jacket\n\t+ Swimwear\n* Toiletries:\n\t+ Toothbrush and toothpaste\n\t+ Deodorant\n\t+ Shampoo and conditioner\n\t+ Soap\n\t+ Razor and shaving cream (if needed)\n* Electronics:\n\t+ Phone\n\t+ Camera\n\t+ Portable charger\n* Food and drinks:\n\t+ Water bottle\n\t+ Non-perishable snacks\n\t+ Fruits and vegetables\n\t+ Cheese and crackers\n* Miscellaneous:\n\t+ Sunscreen\n\t+ Insect repellent\n\t+ Beach towel\n\t+ Cash and ID\n\nEasy to forget: Don't forget to pack sunscreen."
        var chat = Conversation(modelId: ModelCatalog.llama3_2_1B.id, messages: [
            ChatMessage(role: .user, text: "What should I pack for a weekend by the sea?"),
            ChatMessage(role: .assistant, text: reply),
        ])
        chat.persona = .dayOut
        chat.refreshTitle()
        return chat
    }()

    /// A week of chats for the list, one a day old, down to one that goes today.
    private static let previewHistory: [Conversation] = {
        let samples: [(String, String, Persona, Double)] = [
            ("What is this light?", "**That is the engine warning light.**\n\nSteady means you can usually drive gently and have it checked soon. Flashing means pull over somewhere safe and turn the engine off.", .roadside, 0.5),
            ("Why are sunsets red?", "Sunlight crosses far more air at dusk, and air scatters the blue away first.", .curious, 2.5),
            ("Tacos for four", "Tortillas, beans, limes, onion, coriander.", .dayOut, 3.5),
            ("Pharmacy in Spanish", "¿Dónde está la farmacia, por favor?", .travel, 4.5),
            ("Negative times negative", "Think of it as taking away a debt.", .tutor, 6.5),
        ]
        return samples.map { ask, answer, persona, age in
            let sources: [String]? = persona.guide == nil ? nil : ["Warning lights"]
            var chat = Conversation(modelId: ModelCatalog.qwen2VL2B.id, messages: [
                ChatMessage(role: .user, text: ask),
                ChatMessage(role: .assistant, text: answer, sources: sources),
            ], createdAt: Date().addingTimeInterval(-age * 86_400))
            chat.persona = persona
            chat.refreshTitle()
            return chat
        }
    }()
    #else
    private func seedPreview() {}
    #endif

    // MARK: Device gate

    func refreshDevice() {
        guard !isPreview else { return }
        device = DeviceCapability.current()
        appleStatus = AppleIntelligence.status()
    }

    /// Switch to Apple's model without downloading anything.
    func startWithApple() {
        backend = .apple
        finishWelcome()
    }

    func verdict(for entry: ModelEntry) -> Verdict {
        DeviceCapability.verdict(for: entry, report: device)
    }

    /// Models this phone may run, in catalog order.
    var offeredEntries: [ModelEntry] {
        ModelCatalog.entries(for: device.tier)
    }

    /// The model that would look at a picture: the selected one if it can, else
    /// the first installed vision model. Nil means nothing on the phone can.
    var visionEntry: ModelEntry? {
        if selectedEntry.seesPhotos, store.installedModel(for: selectedEntry) != nil { return selectedEntry }
        return ModelCatalog.vision.first { store.installedModel(for: $0) != nil }
    }

    var canLook: Bool { visionEntry != nil && !usingApple }

    /// The thing to check before leaving Wi-Fi: is the chosen model on the phone.
    /// Apple's model counts once it is available; iOS keeps it resident.
    var readyForOffline: Bool {
        usingApple || guidesOnly || store.installedModel(for: selectedEntry) != nil
    }

    /// Days until a conversation is deleted, rounded up. Zero means today.
    func daysLeft(for conversation: Conversation) -> Int {
        let seconds = ConversationStore.expiry(of: conversation).timeIntervalSinceNow
        return max(0, Int((seconds / 86_400).rounded(.up)))
    }

    // MARK: Model selection

    func select(_ entry: ModelEntry) {
        guard entry != selectedEntry else { return }
        selectedEntry = entry
        UserDefaults.standard.set(entry.id, forKey: Self.selectedKey)
        Task {
            await speaker.forgetNaturalVoice()
        await engine.unload()
            await syncEngineState()
        }
    }

    private static let selectedKey = "lantern.selectedModel"

    private static func rememberedEntry() -> ModelEntry? {
        guard let id = UserDefaults.standard.string(forKey: selectedKey) else { return nil }
        return ModelCatalog.entry(id: id)
    }

    /// Models added from Hugging Face, observed so the lists update.
    private(set) var customModels: [ModelEntry] = CustomModels.entries

    /// Show the options meant for experienced users, such as adding a model.
    var showsAdvanced = UserDefaults.standard.bool(forKey: "lantern.advanced") {
        didSet { UserDefaults.standard.set(showsAdvanced, forKey: "lantern.advanced") }
    }

    func addCustomModel(_ entry: ModelEntry) throws {
        try CustomModels.add(entry)
        customModels = CustomModels.entries
        // Added again: the one in use is now the version just looked at.
        if selectedEntry.id == entry.id { selectedEntry = entry }
        store.refresh()
    }

    /// Delete its files if it was downloaded, then take it off the list.
    func removeCustomModel(_ entry: ModelEntry) {
        if selectedEntry == entry { select(ModelCatalog.defaultEntry) }
        Task {
            if await engine.loadedEntry?.id == entry.id { await engine.unload() }
            // Half a download counts too.
            do { try store.remove(entry) } catch { lastError = error.localizedDescription }
            try? CustomModels.remove(entry)
            customModels = CustomModels.entries
            await syncEngineState()
        }
    }

    func removeModel(_ entry: ModelEntry) {
        Task {
            if await engine.loadedEntry?.id == entry.id { await engine.unload() }
            do { try store.remove(entry) } catch { lastError = error.localizedDescription }
            // Never leave the light pointing at a model that is gone.
            if selectedEntry == entry, let other = store.installedEntries.first { select(other) }
            await syncEngineState()
        }
    }

    // MARK: Loading

    /// The persona's instructions, with the About you notes after them when
    /// there are any. Every engine is told the same thing.
    var instructions: String {
        // A small model told a name next to a guide starts writing lines for
        // that person, so the safety helpers are not given it.
        guard let block = profile.promptBlock(naming: persona.guide == nil) else { return persona.instructions }
        return persona.instructions + "\n\n" + block
    }

    /// Call after About you changes, so the next reply is written with it.
    func profileChanged() {
        // Mid-reply it waits, so the turn being written stays in the model's memory.
        if isBusy { profileIsStale = true } else { resetEngineConversation() }
    }

    private func applyProfile() {
        guard profileIsStale, !isBusy else { return }
        profileIsStale = false
        resetEngineConversation()
    }

    /// Where a message's picture lives, for rebuilding a conversation with it.
    private var pictureURL: @Sendable (String) -> URL {
        let images = images
        return { images.url(for: $0) }
    }

    /// The conversation as the model should be told it: finished turns only.
    /// The turn being answered goes to the model as the prompt, so it must not
    /// also sit in the history, and an empty reply there teaches the model to
    /// say almost nothing. Both happened whenever a model loaded mid-send, such
    /// as the switch to a vision model when a photo is attached: the reply was "I".
    private var settledHistory: [ChatMessage] {
        var messages = current.messages
        if let id = streamingMessageId, let index = messages.firstIndex(where: { $0.id == id }) {
            messages.removeSubrange(max(0, index - 1)...)
        }
        return Repeats.removed(from: messages.filter { message in
            guard message.role == .assistant else { return true }
            let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return !text.isEmpty && !text.hasPrefix("(no reply:")
        }).map(Self.forModel)
    }

    /// The built-in phrases are kept from the model. Shown them, a small one
    /// writes more that look the same and are made up.
    nonisolated static func forModel(_ message: ChatMessage) -> ChatMessage {
        guard message.phrases != nil else { return message }
        var told = message
        told.text = "The built-in phrases for that are on the screen."
        return told
    }

    /// A model someone added can be broken in ways that end the app before any
    /// error reaches us. A note is left while it works; finding it there next
    /// time means it did, so say so once instead of closing again.
    func beginTrial(defaults: UserDefaults = .standard) throws {
        guard !usingApple, !ModelCatalog.builtIn.contains(where: { $0.id == selectedEntry.id }) else { return }
        if defaults.string(forKey: Self.trialKey) == selectedEntry.id {
            defaults.removeObject(forKey: Self.trialKey)
            throw CustomModelError.closedTheApp(selectedEntry.displayName)
        }
        defaults.set(selectedEntry.id, forKey: Self.trialKey)
    }

    func endTrial(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: Self.trialKey) }

    private static let trialKey = "modelBeingTried"

    /// Load the selected model if it is not already resident. Reload on demand is
    /// this: after a pressure unload the next send lands here.
    func ensureLoaded() async throws {
        if usingApple {
            await apple.beginConversation(instructions: instructions, history: settledHistory)
            return
        }
        guard store.installedModel(for: selectedEntry) != nil else {
            throw ModelStoreError.notInstalled(selectedEntry.id)
        }
        let already = await engine.loadedEntry
        if already == selectedEntry, engineState != .empty { return }
        await syncEngineState()
        let started = ContinuousClock.now
        try await engine.load(selectedEntry, from: store.directory(for: selectedEntry), tier: device.tier)
        lastLoadSeconds = Self.seconds(ContinuousClock.now - started)
        unloadedByPressure = false
        try await engine.beginConversation(instructions: instructions, history: settledHistory, pictureURL: pictureURL, steady: persona.guide != nil)
        await syncEngineState()
    }

    /// Ask the engine where the context stands. Cheap; called after each turn.
    private func syncContext() async {
        if usingApple {
            context = nil
            return
        }
        context = await engine.loadedEntry == nil ? nil : await engine.contextUsage
    }

    private static func snapshotOffMain() async -> MemorySnapshot {
        await Task.detached(priority: .utility) { InferenceEngine.memorySnapshot() }.value
    }

    private static func seconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    private func syncEngineState() async {
        engineState = await engine.state
        await syncContext()
    }

    // MARK: Conversations

    /// A fresh chat with the same helper, or with the one given.
    func newConversation(with helper: Persona? = nil) {
        leaveChat()
        current = Conversation(modelId: selectedEntry.id)
        fact = Facts.random()
        if let helper, helper != persona { persona = helper } else { resetEngineConversation() }
    }

    /// Back to the lantern.
    func goHome() { newConversation(with: .general) }

    /// Stop writing, keeping what has arrived so far with the chat it belongs to.
    private func leaveChat() {
        lastError = nil
        speaker.stop()
        // Whatever is still being made was for the chat being left.
        drawing?.cancel()
        compaction?.cancel()
        reply?.cancel()
        guard let id = streamingMessageId else { return }
        Task { await engine.cancelGeneration() }
        if let partial = streamingText, !partial.isEmpty {
            update(id) { $0.text = partial }
        } else {
            current.messages.removeAll { $0.id == id }
        }
        persist()
        streamingMessageId = nil
        streamingText = nil
    }

    /// Everything in history, including the chat on screen.
    func deleteAllConversations() {
        leaveChat()
        conversations.deleteAll()
        history.removeAll()
        images.purge(keeping: [])
        goHome()
    }

    func open(_ conversation: Conversation) {
        guard conversation.id != current.id else { return }
        leaveChat()
        current = conversation
        // Carry on with the model it was started with, if that is still here.
        if let entry = ModelCatalog.entry(id: conversation.modelId), store.installedModel(for: entry) != nil { selectedEntry = entry }
        let helper = conversation.persona ?? .general
        if helper != persona { persona = helper } else { resetEngineConversation() }
    }

    /// The answer on a device whose chip runs no model: the page that fits, from
    /// whichever guide has it, or a plain word about what does work here.
    private func answerFromGuides(_ prompt: String, into id: UUID) async {
        let library = await library.value
        let open = persona.guide
        // Every guide, whichever is open: in First aid alone, "flat tire"
        // finds "lay them flat".
        let guides = Guide.allCases
        // "Tell me a joke" is not about where you told people you would be.
        let query = prompt.replacing(/(?i)^\s*(please )?(can you |could you )?(tell|show|give) me( about)?\s/, with: "")
        let found = await Task.detached {
            guides.compactMap { guide in library.retrieve(query, in: guide).first.map { (guide, $0) } }.max { $0.1.score < $1.1.score }
        }.value
        guard !Task.isCancelled else { return }
        if let (guide, best) = found, best.score >= GuideLibrary.clearMatch {
            if open != guide, let helper = Persona.allCases.first(where: { $0.guide == guide }) { persona = helper }
            update(id) {
                $0.sources = [best.passage.title]
                $0.text = ReplyBlocks.numbered(fromGuide: best.passage.text)
            }
        } else {
            update(id) { $0.text = Self.guidesOnlyReply(in: open) }
        }
        streamingMessageId = nil
        persist()
    }

    static func guidesOnlyReply(in guide: Guide?) -> String {
        if guide != nil { return "No page in this guide fits that. Try the problem in a few words, like \u{201C}bleeding\u{201D} or \u{201C}flat tire\u{201D}. If someone is in danger, call for help now." }
        return "\(DeviceCapability.chipReason) Lantern can still open its First aid, Roadside and Outdoors guides, and its allergy and emergency phrases for travel. Those are built in and work with no internet."
    }

    /// Point the engine at the conversation on screen. Cheap: the KV cache is
    /// dropped and rebuilt from the message list on the next send.
    private func resetEngineConversation() {
        let messages = settledHistory
        let instructions = self.instructions
        Task {
            await apple.beginConversation(instructions: instructions, history: messages)
            if await engine.loadedEntry == selectedEntry {
                try? await engine.beginConversation(instructions: instructions, history: messages, pictureURL: pictureURL, steady: persona.guide != nil)
            }
            await engine.dropContext()
        }
    }

    func delete(_ conversation: Conversation) {
        if current.id == conversation.id { leaveChat() }
        try? conversations.delete(conversation.id)
        for name in conversation.messages.compactMap(\.imageName) { images.delete(name) }
        history.removeAll { $0.id == conversation.id }
        if current.id == conversation.id { newConversation() }
    }

    private func persist() {
        current.persona = persona
        current.updatedAt = Date()
        current.refreshTitle()
        try? conversations.save(current)
        history.removeAll { $0.id == current.id }
        history.insert(current, at: 0)
    }

    // MARK: Sending

    func send(_ text: String) {
        var prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let picture = pendingImage
        if picture != nil, prompt.isEmpty { prompt = "What is in this picture?" }
        guard !prompt.isEmpty, !isBusy else { return }
        lastError = nil
        speaker.stop()
        var imageName: String?
        var imageURL: URL?
        if let picture {
            // A picture needs a model that can see. Switch to one if the
            // selected model cannot, or say so if none is on the phone.
            guard let vision = visionEntry else {
                lastError = "No model here sees photos yet. Get one under This \(Platform.product)."
                return
            }
            if vision != selectedEntry { select(vision) }
            do {
                let name = try images.save(picture)
                imageName = name
                imageURL = images.url(for: name)
            } catch {
                lastError = "The picture could not be saved."
                return
            }
            pendingImage = nil
        }
        current.messages.append(ChatMessage(role: .user, text: prompt, imageName: imageName))
        let assistant = ChatMessage(role: .assistant, text: "")
        current.messages.append(assistant)
        persist()
        isGenerating = true

        streamingMessageId = assistant.id
        streamingText = ""
        let guide = persona.guide
        let library = library
        let asked = current.messages.filter { $0.role == .user }.map(\.text).dropLast()
        let opened = Set(current.messages.compactMap { $0.sources?.first })
        let chat = current.id
        speedTrace = []

        reply = Task {
            defer {
                isGenerating = false
                live = nil
                streamingText = nil
                streamingMessageId = nil
            }
            do {
                // Grounding: the safety helpers answer from the bundled guide.
                // Retrieval is a few milliseconds of BM25 plus one sentence
                // embedding, off the main actor.
                var hits: [RetrievedPassage] = []
                // It must not guess what it is, or who made it.
                if imageURL == nil, let about = AboutItself.answer(to: prompt, writer: writer, device: Platform.product) {
                    update(assistant.id) { $0.text = about }
                    streamingMessageId = nil
                    persist()
                    resetEngineConversation()
                    return
                }
                // Allergies and emergencies in another language are answered
                // here, not by a model: nobody can check words they do not speak.
                if imageURL == nil, let phrases = Phrasebook.answer(to: prompt, after: Array(asked), travelling: persona == .travel) {
                    update(assistant.id) { $0.text = phrases.text; $0.phrases = phrases.lines }
                    streamingMessageId = nil
                    persist()
                    resetEngineConversation()
                    return
                }
                if guidesOnly {
                    await answerFromGuides(prompt, into: assistant.id)
                    return
                }
                // "Should I lie down?" while traveling is for the first aid guide.
                if guide == nil, imageURL == nil, let query = Phrasebook.firstAidQuery(for: prompt, after: Array(asked), travelling: persona == .travel) {
                    let library = await library.value
                    let best = await Task.detached { library.retrieve(query, in: .firstAid).first }.value
                    try Task.checkCancellation()
                    if let best, best.score >= GuideLibrary.clearMatch {
                        update(assistant.id) {
                            $0.sources = [best.passage.title]
                            $0.text = ReplyBlocks.numbered(fromGuide: best.passage.text)
                        }
                        streamingMessageId = nil
                        persist()
                        resetEngineConversation()
                        return
                    }
                }
                if let guide {
                    let library = await library.value
                    let query = GuideLibrary.query(for: prompt, after: asked)
                    hits = await Task.detached { library.retrieve(query, in: guide) }.value
                    try Task.checkCancellation()
                    if !hits.isEmpty { update(assistant.id) { $0.sources = hits.map(\.passage.title) } }
                }
                // The first time a page clearly fits, the page is the answer,
                // before any model loads. A 1B model copies it well most of the
                // time, and most of the time is not enough for CPR. The model
                // answers what comes after.
                if imageURL == nil, let best = hits.first, best.score >= GuideLibrary.clearMatch,
                   !opened.contains(best.passage.title) {
                    update(assistant.id) { $0.text = ReplyBlocks.numbered(fromGuide: best.passage.text) }
                    streamingMessageId = nil
                    persist()
                    resetEngineConversation()
                    return
                }
                try beginTrial()
                defer { endTrial() }
                try await ensureLoaded()
                // Near the end of the window, fold the older turns into a summary
                // first, so the person does not have to start a new chat.
                if let context, context.isCritical {
                    await compactNow()
                }
                var modelPrompt = prompt
                if guide != nil {
                    if hits.isEmpty {
                        modelPrompt = GuideLibrary.uncoveredPrompt(question: prompt)
                    } else {
                        // The best page only. Given three, a small model reads
                        // all of them out; the others stay a tap away.
                        modelPrompt = GuideLibrary.groundedPrompt(question: prompt, passages: Array(hits.prefix(1)))
                    }
                }
                var buffer = ""
                // The safety helpers may say the same thing twice: a step
                // worth repeating is the right answer.
                let earlier = guide == nil ? settledHistory.filter { $0.role == .assistant }.suffix(6).map(\.text) : []
                // Greeted once is enough. A small model says hello every time.
                let name = asked.isEmpty ? "" : profile.name
                // A voice cut off mid-breath still has the graphics chip.
                await speaker.settle()
                attempts: for attempt in 0 ... 1 {
                    buffer = ""
                    var tokens = 0
                    var isFresh = earlier.isEmpty || attempt == 1
                    let started = ContinuousClock.now
                    var lastText = started
                    var lastLive = started
                    var lastTokens = 0
                    live = LiveStats(tokens: 0, elapsed: 0, tokensPerSecond: 0, memory: await Self.snapshotOffMain())
                    // Left while the model was loading: this belongs to no chat now.
                    try Task.checkCancellation()
                    let events = usingApple ? await apple.stream(modelPrompt) : await engine.stream(modelPrompt, imageURL: imageURL)
                    for try await event in events {
                        switch event {
                        case .token(let piece):
                            buffer += piece
                            tokens += 1
                            if !isFresh {
                                switch Repeats.judge(buffer, isFinished: false, against: earlier) {
                                case .fresh: isFresh = true
                                case .unsure: continue
                                case .repeated:
                                    // Stuck. Start again, more freely, from a
                                    // chat without the repeats and the reply
                                    // that is doing the pulling.
                                    try await startAfresh(without: buffer)
                                    continue attempts
                                }
                            }
                            // Text ten times a second, the readout twice. Every update
                            // lays the reply out again, and more often looks the same.
                            let now = ContinuousClock.now
                            if now - lastText > .milliseconds(100) {
                                streamingText = Greeting.removed(from: buffer, name: name)
                                lastText = now
                            }
                            if now - lastLive > .milliseconds(500) {
                                let elapsed = Self.seconds(now - started)
                                // MLX's memory counters take the allocator lock; never
                                // wait for that on the main thread.
                                let memory = await Self.snapshotOffMain()
                                live = LiveStats(
                                    tokens: tokens,
                                    elapsed: elapsed,
                                    tokensPerSecond: elapsed > 0 ? Double(tokens) / elapsed : 0,
                                    memory: memory)
                                let gap = Self.seconds(now - lastLive)
                                if gap > 0 { speedTrace.append(Double(tokens - lastTokens) / gap) }
                                lastTokens = tokens
                                lastLive = now
                            }
                        case .finished(let stats):
                            update(assistant.id) { $0.text = Greeting.removed(from: buffer, name: name); $0.stats = stats }
                            lastStats = stats
                            impact.record(stats: stats, promptCharacters: prompt.count + buffer.count)
                        }
                    }
                    break
                }
                update(assistant.id) { $0.text = Greeting.removed(from: buffer, name: name) }
            } catch is CancellationError {
                // Stopped by the user or by a pressure unload; keep what arrived.
                // Stopped before the first word: take the empty reply away.
                if let partial = streamingText, !partial.isEmpty {
                    update(assistant.id) { $0.text = partial }
                } else {
                    current.messages.removeAll { $0.id == assistant.id && $0.text.isEmpty }
                }
            } catch {
                if current.id == chat { lastError = error.localizedDescription }
                update(assistant.id) { message in
                    if message.text.isEmpty { message.text = "(no reply: \(error.localizedDescription))" }
                }
            }
            // The person may have moved to another chat; leaveChat saved this one.
            if current.id == chat { persist() }
            await syncEngineState()
            // Finished, so the reply counts as said when the model is told again.
            if streamingMessageId == assistant.id { streamingMessageId = nil }
            isGenerating = false
            applyProfile()
        }
    }

    /// Forget the turns that keep producing the same reply, and write with more
    /// variety from here on.
    private func startAfresh(without reply: String) async throws {
        let messages = settledHistory, chat = current.id
        var fresh: [ChatMessage] = []
        for message in messages {
            if message.role == .assistant, Repeats.judge(message.text, isFinished: true, against: [reply]) == .repeated {
                if fresh.last?.role == .user { fresh.removeLast() }
            } else {
                fresh.append(message)
            }
        }
        if usingApple {
            await apple.beginConversation(instructions: instructions, history: fresh)
        } else {
            await engine.abandonGeneration()
            // Left or deleted while waiting: the new chat must not get this one's words.
            try Task.checkCancellation()
            guard current.id == chat else { throw CancellationError() }
            try await engine.beginConversation(instructions: instructions, history: fresh, pictureURL: pictureURL, varied: true)
        }
    }

    func stop() {
        reply?.cancel()
        Task { await engine.cancelGeneration() }
    }

    /// Text for one message's stats line: Apple's numbers are estimates.
    static func statsLine(_ stats: GenerationStats) -> String {
        let prefix = stats.estimated == true ? "About " : ""
        return String(format: "%@%.0f tokens a second, %d tokens, first after %.1f s", prefix, stats.tokensPerSecond, stats.generatedTokens, stats.timeToFirstToken)
    }

    // MARK: Compaction

    /// Fold everything but the last two turns into a summary and keep going.
    /// The full transcript stays on disk; a system line in the chat marks where
    /// the summary took over.
    func compact() {
        guard !isBusy, context?.tokens ?? 0 > 0 else { return }
        compaction = Task {
            await compactNow()
            compaction = nil
            applyProfile()
        }
    }

    private func compactNow() async {
        isCompacting = true
        defer { isCompacting = false }
        let chat = current.id
        do {
            try await ensureLoaded()
            if usingApple {
                // Apple's session manages its own window; nothing to fold.
                return
            }
            // When Apple's model is available it writes the summary: the
            // downloaded model keeps its memory and the phone its time.
            let summary = try await engine.compact(using: appleStatus.isAvailable ? apple : nil)
            guard !Task.isCancelled, current.id == chat else { return }
            current.messages.append(ChatMessage(
                role: .system,
                text: "Older messages were summarized to keep the conversation going: " + summary))
            persist()
        } catch is CancellationError {
        } catch EngineError.nothingToCompact {
            // Too short to matter; the rotating cache handles it.
        } catch {
            lastError = error.localizedDescription
        }
        await syncEngineState()
    }

    private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
        guard let index = current.messages.firstIndex(where: { $0.id == id }) else { return }
        change(&current.messages[index])
    }

    // MARK: Memory pressure policy

    /// Warning while a reply is streaming: keep the weights, drop the KV cache and
    /// MLX's buffer pool so the reply can finish. Warning while idle, or critical
    /// at any time: unload the weights entirely. Background: drop the context,
    /// because a resident model is the first thing jetsam takes. Either way the
    /// next send reloads what it needs.
    private func wirePressure() {
        pressure.onWarning = { [weak self] in
            guard let self else { return }
            Task {
                if self.isGenerating {
                    await self.engine.dropContext()
                } else {
                    await self.unloadForPressure()
                }
            }
        }
        pressure.onCritical = { [weak self] in
            guard let self else { return }
            self.reply?.cancel()
            self.benchmark?.cancel()
            Task { await self.unloadForPressure() }
        }
        pressure.onBackground = { [weak self] in
            guard let self else { return }
            self.endTrial()
            Task { await self.engine.dropContext() }
        }
        pressure.onForeground = { [weak self] in
            guard let self else { return }
            self.refreshDevice()
            self.pressure.clear()
            self.deleteExpired()
        }
    }

    /// Chats past their seven days, and the pictures that were in them. At
    /// launch, whenever the app comes back, and every hour while it stays open.
    func deleteExpired(now: Date = Date()) {
        guard !isPreview else { return }
        if conversations.purgeExpired(now: now) > 0 { history = conversations.loadAll() }
        // The one on screen goes too, unless something is being written in it.
        if !current.messages.isEmpty, !isBusy, ConversationStore.expiry(of: current) <= now { goHome() }
        images.purge(keeping: Set((history + [current]).flatMap { $0.messages.compactMap(\.imageName) }))
    }

    private func unloadForPressure() async {
        await speaker.forgetNaturalVoice()
        await engine.unload()
        unloadedByPressure = true
        await syncEngineState()
    }

    // MARK: Benchmark

    func runBenchmark(_ mode: BenchmarkMode) {
        guard benchmark == nil, !isGenerating else { return }
        benchmarkProgress = "Loading model"
        benchmark = Task {
            defer {
                benchmark = nil
                benchmarkProgress = nil
            }
            do {
                try beginTrial()
                defer { endTrial() }
                try await ensureLoaded()
                let kind = usingApple ? BackendKind.apple : .lantern
                let runner = BenchmarkRunner(engine: usingApple ? apple : engine, backend: kind)
                let report = try await runner.run(
                    mode: mode,
                    modelId: usingApple ? "apple/foundation-model" : selectedEntry.id,
                    tier: device.tier,
                    loadSeconds: usingApple ? 0 : lastLoadSeconds
                ) { message in
                    Task { @MainActor in self.benchmarkProgress = message }
                }
                lastBenchmark = report
                benchmarks[kind] = report
                // The benchmark's sessions were throwaway; put the conversation back.
                try await engine.beginConversation(instructions: instructions, history: settledHistory, pictureURL: pictureURL, steady: persona.guide != nil)
            } catch is CancellationError {
                // Stopped by the user.
            } catch {
                lastError = error.localizedDescription
            }
            await syncEngineState()
        }
    }

    func stopBenchmark() {
        benchmark?.cancel()
        Task { await engine.cancelGeneration() }
    }
}

/// Readout during generation. Refreshed with the text, about thirty times a second.
nonisolated struct LiveStats: Sendable, Equatable {
    let tokens: Int
    let elapsed: Double
    let tokensPerSecond: Double
    let memory: MemorySnapshot
}
