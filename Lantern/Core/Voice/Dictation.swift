import AVFoundation
import Observation
import Speech

/// Speaking instead of typing.
///
/// An app cannot press the keyboard's own dictation key, so the composer has a
/// microphone of its own. It uses Apple's `SpeechAnalyzer`, which works only on
/// the device and never sends a voice to Apple. The older recogniser is avoided
/// on purpose: it can use a server, and its permission box says so.
@Observable
final class Dictation {
    enum State: Equatable {
        case idle
        /// Asking for the microphone and waking the speech model.
        case preparing
        /// The first time in a language, the system fetches its speech model.
        case fetching
        case listening
        /// The microphone is off; the last words are being settled.
        case finishing
    }

    enum Problem: Equatable {
        case microphoneOff, language, needsNetworkOnce, failed

        var message: String {
            switch self {
            case .microphoneOff: "Lantern is not allowed to use the microphone. You can change that in Settings."
            case .language: "This \(Platform.device) cannot turn speech into text in your language yet. You can still type."
            case .needsNetworkOnce: "Speaking needs a small one-time download from Apple. Try again when you are online. After that it works offline."
            case .failed: "The microphone could not start. Something else may be using it. Try again, or type instead."
            }
        }
    }

    private(set) var state = State.idle
    /// Everything heard since the microphone was turned on.
    private(set) var words = ""
    var problem: Problem?

    var isOn: Bool { state != .idle }

    /// On a Mac this needs macOS 26, and Lantern runs on 15 too.
    static var isSupported: Bool {
        if #available(macOS 26, *) { true } else { false }
    }

    /// Long enough to think, short enough not to leave the microphone open.
    static let quietAfterWords: Duration = .seconds(3)
    static let quietBeforeWords: Duration = .seconds(10)

    private var work: Task<Void, Never>?
    private var microphone: Microphone?
    private var lastHeard = ContinuousClock.now

    func start() {
        guard state == .idle, #available(macOS 26, *) else { return }
        state = .preparing
        words = ""
        problem = nil
        work = Task {
            do {
                try await listen()
            } catch is CancellationError {
            } catch let known as DictationError {
                problem = known.problem
            } catch {
                problem = .failed
            }
            microphone?.stop()
            microphone = nil
            state = .idle
        }
    }

    /// Turn the microphone off and wait for the last words to settle.
    func finish() async {
        guard let work else { return }
        if let microphone {
            state = .finishing
            microphone.stop()
        } else {
            work.cancel()
        }
        await work.value
    }

    @available(macOS 26, *)
    private func listen() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw DictationError(problem: .microphoneOff) }
        let transcriber = try await Self.transcriber()
        if try await Self.needsModel(transcriber) {
            state = .fetching
            do { try await Self.fetchModel(transcriber) } catch { throw DictationError(problem: .needsNetworkOnce) }
        }
        try Task.checkCancellation()
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw DictationError(problem: .language)
        }
        try Task.checkCancellation()
        let microphone = Microphone()
        let sound = try microphone.start(format: format)
        self.microphone = microphone
        state = .listening
        lastHeard = .now
        let watch = Task { await stopWhenQuiet() }
        defer { watch.cancel() }
        try await Self.transcribe(sound, with: transcriber) { [weak self] heard in
            self?.words = heard
            self?.lastHeard = .now
        }
    }

    private func stopWhenQuiet() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            let limit = words.isEmpty ? Self.quietBeforeWords : Self.quietAfterWords
            if state == .listening, ContinuousClock.now - lastHeard > limit {
                state = .finishing
                microphone?.stop()
                return
            }
        }
    }

    // MARK: Apple's speech model

    @available(macOS 26, *)
    static func transcriber(for wanted: Locale = .current) async throws -> DictationTranscriber {
        var locale = await DictationTranscriber.supportedLocale(equivalentTo: wanted)
        if locale == nil {
            // English as spoken in Nigeria is still English.
            let language = wanted.language.languageCode
            locale = await DictationTranscriber.supportedLocales.first { $0.language.languageCode == language }
        }
        guard let locale else { throw DictationError(problem: .language) }
        return DictationTranscriber(
            locale: locale, contentHints: [.shortForm], transcriptionOptions: [.punctuation],
            reportingOptions: [.volatileResults, .frequentFinalization], attributeOptions: [])
    }

    @available(macOS 26, *)
    private static func needsModel(_ transcriber: DictationTranscriber) async throws -> Bool {
        await AssetInventory.status(forModules: [transcriber]) != .installed
    }

    @available(macOS 26, *)
    private static func fetchModel(_ transcriber: DictationTranscriber) async throws {
        try await AssetInventory.assetInstallationRequest(supporting: [transcriber])?.downloadAndInstall()
    }

    /// Report everything heard so far, each time it changes, until the sound ends.
    @available(macOS 26, *)
    static func transcribe(
        _ sound: AsyncStream<AnalyzerInput>, with transcriber: DictationTranscriber, heard: @escaping (String) -> Void
    ) async throws {
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        // Returns when the sound ends; then the last words are made final, which
        // ends the results below.
        let feeding = Task {
            if let last = try await analyzer.analyzeSequence(sound) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        }
        defer { feeding.cancel() }
        var transcript = SpokenWords()
        for try await result in transcriber.results {
            transcript.hear(String(result.text.characters), isFinal: result.isFinal)
            heard(transcript.text)
        }
        try await feeding.value
    }
}

nonisolated struct DictationError: Error {
    let problem: Dictation.Problem
}

/// Words that are settled, then the ones still being worked out, which each new
/// result replaces.
nonisolated struct SpokenWords: Equatable {
    private var settled = ""
    private var tentative = ""

    var text: String { Self.join(settled, tentative) }

    mutating func hear(_ words: String, isFinal: Bool) {
        if isFinal {
            settled = Self.join(settled, words)
            tentative = ""
        } else {
            tentative = words
        }
    }

    /// One space between, whichever side already brought one.
    static func join(_ first: String, _ second: String) -> String {
        let second = second.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = first.trimmingCharacters(in: .whitespaces)
        if first.isEmpty { return second }
        if second.isEmpty { return first }
        return first + (first.hasSuffix("\n") ? "" : " ") + second
    }
}

/// The microphone as a stream of sound in the format the speech model wants.
/// Nothing is written to disk: each piece is handed over and forgotten.
nonisolated final class Microphone: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var end: (() -> Void)?
    private var observers: [NSObjectProtocol] = []

    @available(macOS 26, *)
    func start(format: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        #endif
        let input = engine.inputNode
        let natural = input.outputFormat(forBus: 0)
        guard natural.sampleRate > 0, natural.channelCount > 0,
              let converter = AVAudioConverter(from: natural, to: format) else { throw DictationError(problem: .failed) }
        converter.primeMethod = .none
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        end = { continuation.finish() }
        input.installTap(onBus: 0, bufferSize: 4096, format: natural) { buffer, _ in
            if let ready = Self.convert(buffer, with: converter, to: format) {
                continuation.yield(AnalyzerInput(buffer: ready))
            }
        }
        // A phone call, or headphones pulled out: stop and keep what was heard.
        var names: [Notification.Name] = [.AVAudioEngineConfigurationChange]
        #if os(iOS)
        names.append(AVAudioSession.interruptionNotification)
        #endif
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.stop() }
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            stop()
            throw error
        }
        return stream
    }

    func stop() {
        lock.lock()
        let end = end
        self.end = nil
        lock.unlock()
        guard let end else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        end()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let room = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let ready = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return nil }
        nonisolated(unsafe) var given = false
        nonisolated(unsafe) let source = buffer
        var failure: NSError?
        converter.convert(to: ready, error: &failure) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : source
        }
        return failure == nil && ready.frameLength > 0 ? ready : nil
    }
}
