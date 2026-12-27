#if DEBUG
import Foundation
import AVFoundation
import ImageIO
import MLX
import Speech
#if os(macOS)
import AppKit
#endif

/// A headless check of one model turn, for chasing a bad reply without the UI.
///
/// `--ask=<question>` loads `--model=<id>` (or the selected model), optionally
/// with `--image=<path>` and `--system=<instructions|none>`, prints each token
/// and the stats to stderr, and quits. `--follow=<question>` adds a second turn
/// in the same conversation. The path must be readable by the sandboxed app,
/// such as a file in its own container.
enum EngineProbe {
    @MainActor
    private static func quit() {
        #if os(macOS)
        NSApp.terminate(nil)
        #else
        exit(0)
        #endif
    }

    static func runIfRequested(app: AppState) {
        if let repo = LaunchArguments.value(for: "add-and-ask") {
            // Add a custom model, download it, ask one question, then remove it.
            Task { @MainActor in
                func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
                do {
                    let entry = try await CustomModelInspector.inspect(repo)
                    try app.addCustomModel(entry)
                    log("probe: added \(entry.id), in catalog: \(ModelCatalog.entry(id: entry.id) != nil)")
                    app.store.install(entry)
                    while app.store.status(for: entry).isBusy || app.store.status(for: entry) == .notInstalled {
                        try await Task.sleep(for: .seconds(1))
                        if case .failed = app.store.status(for: entry) { break }
                    }
                    log("probe: store status \(app.store.status(for: entry))")
                    app.select(entry)
                    app.newConversation()
                    app.send(LaunchArguments.value(for: "ask") ?? "Say hello in one short sentence.")
                    try await Task.sleep(for: .milliseconds(200))
                    while app.isGenerating { try await Task.sleep(for: .milliseconds(100)) }
                    log("probe: < \(app.current.messages.last?.text.debugDescription ?? "nil") error=\(app.lastError ?? "none")")
                    app.delete(app.current)
                    app.removeCustomModel(entry)
                    try await Task.sleep(for: .seconds(2))
                    log("probe: removed, in catalog: \(ModelCatalog.entry(id: entry.id) != nil), files: \(FileManager.default.fileExists(atPath: app.store.directory(for: entry).path))")
                } catch {
                    log("probe: add-and-ask error \(error.localizedDescription)")
                }
                quit()
            }
            return
        }
        if let repos = LaunchArguments.value(for: "inspect") {
            Task { @MainActor in
                func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
                for repo in repos.split(separator: ",").map(String.init) {
                    do {
                        let entry = try await CustomModelInspector.inspect(repo)
                        log("probe: inspect \(repo) -> \(entry.kind) \(entry.family) \(entry.parameterBillions)B \(entry.approximateBytes.byteText) kv=\(entry.kvBytesPerToken) tier=\(entry.requiredTier) eos=\(entry.extraEOSTokens) verdict=\(CustomModelInspector.fits(entry, on: app.device))")
                    } catch {
                        log("probe: inspect \(repo) -> refused: \(error.localizedDescription)")
                    }
                }
                quit()
            }
            return
        }
        #if os(macOS)
        if LaunchArguments.has("metrics") {
            Task { @MainActor in
                func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
                let metrics = MacMetrics()
                metrics.start(detailed: true)
                try? await Task.sleep(for: .seconds(3.5))
                for sample in metrics.samples { log("probe: metrics \(sample)") }
                quit()
            }
            return
        }
        #endif
        if let path = LaunchArguments.value(for: "hear"), #available(macOS 26, *) {
            // Turn a recording into text the way the microphone does.
            Task { @MainActor in
                func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
                do {
                    let transcriber = try await Dictation.transcriber(for: LaunchArguments.value(for: "locale").map(Locale.init(identifier:)) ?? .current)
                    log("probe: hear locale=\(transcriber.selectedLocales) status=\(await AssetInventory.status(forModules: [transcriber]))")
                    try await AssetInventory.assetInstallationRequest(supporting: [transcriber])?.downloadAndInstall()
                    guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return quit() }
                    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
                    let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
                    let converter = AVAudioConverter(from: file.processingFormat, to: format)!
                    converter.primeMethod = .none
                    while file.framePosition < file.length, let piece = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) {
                        try file.read(into: piece)
                        if let ready = Microphone.convert(piece, with: converter, to: format) { continuation.yield(AnalyzerInput(buffer: ready)) }
                    }
                    continuation.finish()
                    try await Dictation.transcribe(stream, with: transcriber) { log("probe: heard \($0)") }
                    log("probe: hear done")
                } catch { log("probe: hear error \(error)") }
                quit()
            }
            return
        }
        if LaunchArguments.has("leave") {
            // Leave a chat mid-reply, then ask the next one about it.
            Task { @MainActor in
                func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
                app.goHome()
                app.send("My secret word is pineapple. Write a long story about a pineapple farmer.")
                while (app.streamingText ?? "").count < 200 { try? await Task.sleep(for: .milliseconds(100)) }
                let left = app.current
                app.newConversation()
                app.delete(left)
                while app.isBusy { try? await Task.sleep(for: .milliseconds(100)) }
                app.send("What is my secret word, and what have I asked you so far?")
                while app.isBusy { try? await Task.sleep(for: .milliseconds(100)) }
                log("probe: after leaving: \(app.current.messages.map(\.text))")
                app.newConversation()
                app.send("Pick any animal and describe it in one sentence.")
                while (app.streamingText ?? "").count < 10 { try? await Task.sleep(for: .milliseconds(20)) }
                app.profileChanged()
                while app.isBusy { try? await Task.sleep(for: .milliseconds(100)) }
                app.send("Which animal did you pick?")
                while app.isBusy { try? await Task.sleep(for: .milliseconds(100)) }
                log("probe: after a profile change: \(app.current.messages.map(\.text))")
                app.delete(app.current)
                app.delete(app.current)
                quit()
            }
            return
        }
        if LaunchArguments.has("voices") {
            // Download the natural voices, read with them in silence, delete them.
            Task { @MainActor in
                func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
                let speaker = app.speaker, id = UUID()
                speaker.volume = 0
                let kept = speaker.chosenVoice
                speaker.chosenVoice = nil
                app.getNaturalVoices()
                while app.voices.status.isBusy { log("probe: \(app.voices.status)"); try? await Task.sleep(for: .seconds(3)) }
                log("probe: voices \(app.voices.status)")
                @MainActor func time(_ lines: [String]) async {
                    let began = ContinuousClock.now
                    speaker.read(lines, as: id)
                    while speaker.reading == id { try? await Task.sleep(for: .milliseconds(20)) }
                    log("probe: read \(lines.count) lines naturally=\(speaker.lastWasNatural) in \((ContinuousClock.now - began) / .seconds(1)) s")
                }
                await time(["Step 1. Press hard, directly on the cut.", "Step 2. Do not lift it to look."])
                await time(["¿Dónde está la farmacia más cercana, por favor?"])
                speaker.read(["Step 1. Press hard, directly on the cut.", "Step 2. Do not lift it to look."], as: id)
                try? await Task.sleep(for: .milliseconds(900))
                speaker.stop()
                await speaker.settle()
                log("probe: stopped, reading=\(speaker.reading != nil)")
                await time(["After a stop, it still reads."])
                if LaunchArguments.has("keep") {
                    // On a phone: how fast, how hot, how much memory. Leaves the voices there.
                    func state() -> String { let d = DeviceCapability.current(); return "heat=\(d.thermalState.rawValue) free=\(d.availableMemory >> 20) MB" }
                    log("probe: before \(state())")
                    let natural = NaturalSpeaker()
                    let lines = SpokenReply.lines(of: ReplyBlocks.numbered(fromGuide: GuideLibrary().passages(in: .firstAid).map(\.text).joined(separator: "\n")))
                    var heard = 0.0, worked = 0.0, slowest = 0.0
                    for (index, breath) in lines.prefix(28).flatMap({ SpokenReply.breaths(of: $0) }).enumerated() {
                        MLX.Memory.peakMemory = 0
                        let began = ContinuousClock.now
                        guard let sound = try? await natural.sound(for: breath, voice: NaturalVoice.options[0], folder: app.voices.directory) else { log("probe: failed \(breath)"); continue }
                        let took = (ContinuousClock.now - began) / .seconds(1)
                        if index == 0 { log("probe: first piece \(took) s, loading included") } else { slowest = max(slowest, took); worked += took; heard += Double(sound.count) / NaturalSpeaker.sampleRate }
                        log("probe: piece \(index) \(String(format: "%.1f", Double(sound.count) / NaturalSpeaker.sampleRate)) s in \(String(format: "%.2f", took)) peak \(MLX.Memory.peakMemory >> 20) MB \(state())")
                    }
                    log("probe: \(heard) s of speech in \(worked) s, slowest \(slowest) s, peak \(MLX.Memory.peakMemory >> 20) MB, after \(state())")
                    quit()
                    return
                }
                await speaker.forgetNaturalVoice()
                try? app.voices.remove()
                await time(["Without them, Apple's voice reads."])
                speaker.chosenVoice = kept
                log("probe: voices \(app.voices.status)")
                quit()
            }
            return
        }
        if let words = LaunchArguments.value(for: "say") {
            // Speak with a natural voice into files: `--say=guides` or
            // `--say=a|b`, `--from=<folder of weights>`, `--voice=<file name>`.
            Task { @MainActor in
                await say(words)
                quit()
            }
            return
        }
        if let backend = LaunchArguments.value(for: "bench") {
            Task { @MainActor in
                await bench(app: app, backend: backend)
                quit()
            }
            return
        }
        guard let question = LaunchArguments.value(for: "ask") else { return }
        Task { @MainActor in
            await run(app: app, question: question)
            #if os(macOS)
            NSApp.terminate(nil)
            #else
            exit(0)
            #endif
        }
    }

    @MainActor
    private static func say(_ words: String) async {
        func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
        let folder = LaunchArguments.value(for: "from").map { URL(filePath: $0) } ?? BundleStore(NaturalVoice.bundle, root: .applicationSupportDirectory.appending(path: "Voices")).directory
        let voice = NaturalVoice.option(chosen: LaunchArguments.value(for: "voice").map { NaturalVoice.prefix + $0 }) ?? NaturalVoice.options[0]
        let library = GuideLibrary()
        let texts = words == "guides"
            ? Persona.allCases.compactMap(\.guide).flatMap { library.passages(in: $0) }.map { ReplyBlocks.numbered(fromGuide: $0.text) }
            : words.split(separator: "|").map(String.init)
        let natural = NaturalSpeaker()
        var heard = 0.0, worked = 0.0, slowest = 0.0, failures = 0, count = 0
        let part = LaunchArguments.value(for: "part").flatMap(Int.init)
        for (index, text) in texts.enumerated() where part == nil || index % 4 == part {
            for breath in SpokenReply.lines(of: text).flatMap({ SpokenReply.breaths(of: SpokenReply.spelled($0)) }) {
                let began = ContinuousClock.now
                do {
                    let sound = try await natural.sound(for: breath, voice: voice, folder: folder)
                    let took = (ContinuousClock.now - began) / .seconds(1)
                    heard += Double(sound.count) / NaturalSpeaker.sampleRate; worked += took; slowest = max(slowest, took); count += 1
                    if words == "guides" { if count % 20 == 0 || took > 2 { log("probe: \(count) took \(took) s for \(Double(sound.count) / NaturalSpeaker.sampleRate) s: \(breath.prefix(60))") } } else {
                        let format = AVAudioFormat(standardFormatWithSampleRate: NaturalSpeaker.sampleRate, channels: 1)!
                        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.count))!
                        buffer.frameLength = buffer.frameCapacity
                        buffer.floatChannelData![0].update(from: sound, count: sound.count)
                        let url = URL.temporaryDirectory.appending(path: "say-\(count).caf")
                        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
                        log("probe: say \(count) \(breath.debugDescription) \(url.path)")
                    }
                } catch { failures += 1; log("probe: say failed \(breath.debugDescription) \(error)") }
            }
        }
        log("probe: said \(count) pieces, \(failures) failed, \(Int(heard)) s of speech in \(worked) s, slowest piece \(slowest) s")
    }

    /// `--bench=lantern|apple`: the app's quick benchmark, five prompts from a
    /// cold cache, printed per prompt.
    @MainActor
    private static func bench(app: AppState, backend: String) async {
        func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
        log("probe: apple status \(app.appleStatus)")
        if backend == "apple" {
            app.backend = .apple
        } else {
            app.backend = .lantern
            if let entry = LaunchArguments.value(for: "model").flatMap(ModelCatalog.entry(id:)) { app.select(entry) }
        }
        try? await Task.sleep(for: .milliseconds(300))
        app.runBenchmark(.quick)
        try? await Task.sleep(for: .milliseconds(100))
        while app.benchmarkProgress != nil { try? await Task.sleep(for: .milliseconds(200)) }
        guard let report = app.lastBenchmark else { log("probe: no report, error=\(app.lastError ?? "none")"); return }
        log("probe: bench \(report.backend ?? "?") \(report.modelId) load=\(String(format: "%.2f", report.loadSeconds))s")
        for sample in report.samples {
            log(String(format: "probe: bench #%d first=%.2fs rate=%.1f tok/s tokens=%d prompt=%d peak=%.2f GB",
                       sample.index + 1, sample.timeToFirstToken, sample.tokensPerSecond, sample.generatedTokens,
                       sample.promptTokens, Double(sample.mlxPeakBytes) / 1e9))
        }
    }

    /// The same turn through AppState.send, the path the chat uses, with a
    /// different model loaded first so the switch to this one happens as it
    /// does when a photo is attached. The probe chat is deleted afterwards.
    @MainActor
    private static func throughApp(app: AppState, entry: ModelEntry, question: String, image: URL?, log: (String) -> Void) async {
        // The probe's turns are not the person's: put back what they had counted
        // and chosen.
        let keys = ["lantern.impact", "lantern.selectedModel", "lantern.persona", "lantern.backend"]
        let before = keys.map { ($0, UserDefaults.standard.object(forKey: $0)) }
        defer { for (key, value) in before { UserDefaults.standard.set(value, forKey: key) } }
        if let first = LaunchArguments.value(for: "first").flatMap(ModelCatalog.entry(id:)) {
            app.select(first)
            try? await app.ensureLoaded()
            log("probe: preloaded \(first.id)")
        }
        // A throwaway profile, only when none exists, wiped afterwards.
        let testProfile = app.profile.isEmpty && (LaunchArguments.value(for: "with-name") != nil || LaunchArguments.value(for: "with-memory") != nil)
        if testProfile {
            app.profile.name = LaunchArguments.value(for: "with-name") ?? ""
            if let memory = LaunchArguments.value(for: "with-memory") { app.profile.remember(memory) }
            log("probe: profile block \(app.profile.promptBlock?.debugDescription ?? "none")")
        }
        defer { if testProfile { app.profile.eraseAll() } }
        app.newConversation(with: LaunchArguments.value(for: "persona").flatMap(Persona.init(rawValue:)))
        var turns: [(String, URL?)] = [(question, image)]
        if let follow = LaunchArguments.value(for: "follow") { turns.append((follow, nil)) }
        if let follow = LaunchArguments.value(for: "follow2") { turns.append((follow, nil)) }
        // Many turns at once, split on "|", to see where a long chat goes wrong.
        if let more = LaunchArguments.value(for: "then") { turns += more.split(separator: "|").map { (String($0), nil) } }
        for (prompt, picture) in turns {
            if let picture, let source = CGImageSourceCreateWithURL(picture as CFURL, nil) {
                app.pendingImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
            } else if picture == nil, app.selectedEntry != entry {
                app.select(entry)
            }
            log("probe: > \(prompt)")
            app.send(prompt)
            while app.isGenerating { try? await Task.sleep(for: .milliseconds(100)) }
            let reply = app.current.messages.last
            log("probe: < \(reply?.text.debugDescription ?? "nil") stats=\(reply?.stats.map { "\($0.generatedTokens) tokens" } ?? "none") error=\(app.lastError ?? "none")")
            // How the screen would draw it.
            let text = reply?.text ?? ""
            for block in ReplyBlocks.parse(text) { log("probe:   \(block)") }
            log("probe:   follow-ups \(FollowUps.after(text, persona: app.persona))")
        }
        app.delete(app.current)
    }

    @MainActor
    private static func run(app: AppState, question: String) async {
        func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }
        let entry = LaunchArguments.value(for: "model").flatMap(ModelCatalog.entry(id:)) ?? app.selectedEntry
        let system: String? = switch LaunchArguments.value(for: "system") {
        case "none": nil
        case let text?: text
        case nil: app.persona.instructions
        }
        let image = LaunchArguments.value(for: "image").map { URL(fileURLWithPath: $0) }
        log("probe: model=\(entry.id) tier=\(app.device.tier) image=\(image?.path ?? "none")")
        if LaunchArguments.has("via-app") {
            await throughApp(app: app, entry: entry, question: question, image: image, log: log)
            return
        }
        log("probe: system=\(system ?? "(none)")")
        do {
            try await app.engine.load(entry, from: app.store.directory(for: entry), tier: app.device.tier)
            try await app.engine.beginConversation(instructions: system, history: [])
            if LaunchArguments.has("fingerprint"), let image {
                for _ in 0 ..< 3 { log("probe: pixels \(try await app.engine.debugImageFingerprint(image))") }
                return
            }
            var turns = [(question, image)]
            if let follow = LaunchArguments.value(for: "follow") { turns.append((follow, nil)) }
        if let follow = LaunchArguments.value(for: "follow2") { turns.append((follow, nil)) }
            for (prompt, picture) in turns {
                log("probe: > \(prompt)")
                var reply = ""
                for try await event in await app.engine.stream(prompt, imageURL: picture) {
                    switch event {
                    case .token(let piece): reply += piece
                    case .finished(let stats):
                        log("probe: stats prompt=\(stats.promptTokens) generated=\(stats.generatedTokens) first=\(String(format: "%.2f", stats.timeToFirstToken))s")
                    }
                }
                log("probe: < \(reply.debugDescription)")
            }
        } catch {
            log("probe: error \(error)")
        }
    }
}
#endif
