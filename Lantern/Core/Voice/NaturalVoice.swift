import AVFoundation
import Foundation
import Kokoro
import MLX

/// The natural voices: Kokoro, an open voice model of 82 million parameters by
/// hexgrad (Apache 2.0). An optional download, then it speaks on the device.
nonisolated enum NaturalVoice {
    struct Option: Identifiable, Sendable {
        let file: String
        let name: String
        let detail: String
        var id: String { NaturalVoice.prefix + file }
    }

    static let prefix = "kokoro."

    /// The best graded American and British voices of the fifty it has.
    static let options = [
        Option(file: "af_heart", name: "Heart", detail: "Woman, United States"),
        Option(file: "af_bella", name: "Bella", detail: "Woman, United States"),
        Option(file: "am_michael", name: "Michael", detail: "Man, United States"),
        Option(file: "am_fenrir", name: "Fenrir", detail: "Man, United States"),
        Option(file: "bf_emma", name: "Emma", detail: "Woman, United Kingdom"),
        Option(file: "bm_george", name: "George", detail: "Man, United Kingdom"),
    ]

    static let weights = "kokoro-v1_0.safetensors"

    static let bundle = FileBundle(
        repo: "mlx-community/Kokoro-82M-bf16",
        revision: "a71e4d38b236d968966a2002c4c895dbd12b1c3c",
        folder: "kokoro",
        files: [
            voice("af_heart", "2c1c733b0e6576c810e268d3e440c21dea4e0f0131a3ba4cfc98d7fe6136d094"),
            voice("af_bella", "112d310468cbb3cf23404d3d0b50ad3adf017b87bf38bf9edd15f4ad572df6a3"),
            voice("am_michael", "3940147ded35deba0bb52e8132f89b719298e0520258c34584358aa5a24da2ea"),
            voice("am_fenrir", "9abed964b906c4cae6f404d9849e76260689aea862bc6ca85fc3f5207ba96538"),
            voice("bf_emma", "8878a75a6661305849eeb1d6293a7177250193616e161b4c3100636434dfe69f"),
            voice("bm_george", "a3d9b8995cbbe5536f954b6be2a0f1f312f077118ba0d4d2178fc41dc8306672"),
            FileBundle.File(source: weights, target: weights, size: 327_115_152,
                            sha256: "4e9ecdf03b8b6cf906070390237feda473dc13327cb8d56a43deaa374c02acd8"),
        ])

    private static func voice(_ name: String, _ sha256: String) -> FileBundle.File {
        FileBundle.File(source: "voices/\(name).safetensors", target: "voices/\(name).safetensors", size: 522_320, sha256: sha256)
    }

    /// The voice to use when these are downloaded: the person's choice, or the
    /// first when they have not chosen. Nil when they chose one of Apple's.
    static func option(chosen: String?) -> Option? {
        guard let chosen else { return options[0] }
        return options.first { $0.id == chosen }
    }

    /// Room needed beside a language model that is already loaded.
    static let workingBytes: Int64 = 800_000_000

    static func verdict(report: DeviceReport) -> Verdict {
        if report.isSimulator { return .no("These do not run in the iOS Simulator. Use a real iPhone.") }
        if !report.hasAppleGPU { return .no("This \(Platform.product)'s chip cannot run these. Apple's voices below work.") }
        guard report.hasMetal, report.tier >= .standard else { return .no("These need a \(Platform.product) with 6 GB of memory or more.") }
        if report.freeDisk < DeviceCapability.requiredDiskBytes(for: bundle.totalBytes) { return .no("There is not enough free space for these right now.") }
        return .go
    }
}

/// Turns words into sound, one breath at a time. Loaded on first use.
actor NaturalSpeaker {
    enum Failure: Error { case badSound }

    static let sampleRate = Double(KokoroTTS.Constants.samplingRate)

    private var engine: KokoroTTS?
    private var styles: [String: MLXArray] = [:]

    func sound(for text: String, voice: NaturalVoice.Option, folder: URL) async throws -> [Float] {
        KokoroWork.betweenSteps = { ScreenGate.shared.pause() }
        await ScreenGate.shared.begin()
        defer { ScreenGate.shared.end() }
        Memory.cacheLimit = InferenceLimits.mlxCacheLimitBytes
        let engine = engine ?? KokoroTTS(modelPath: folder.appending(path: NaturalVoice.weights))
        self.engine = engine
        guard let style = try styles[voice.file] ?? loadArrays(url: folder.appending(path: "voices/\(voice.file).safetensors")).values.first else { throw Failure.badSound }
        styles[voice.file] = style
        defer { Memory.clearCache() }
        // A little slower than conversation: these are instructions.
        let (samples, _) = try withError { try engine.generateAudio(voice: style, language: voice.file.hasPrefix("b") ? .enGB : .enUS, text: text, speed: 0.95) }
        // Never play static at someone. The caller has another voice ready.
        guard let peak = samples.map(abs).max(), peak.isFinite, peak > 0.01, peak < 1.5, samples.allSatisfy(\.isFinite) else { throw Failure.badSound }
        return samples
    }

    func forget() {
        guard engine != nil else { return }
        engine = nil
        styles = [:]
        Memory.clearCache()
    }
}

/// Plays sound as it arrives, so reading starts with the first breath.
final class NaturalPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: NaturalSpeaker.sampleRate, channels: 1)!
    /// Pieces handed over and not yet heard.
    private(set) var waiting = 0
    var isRunning: Bool { engine.isRunning }

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    func start(volume: Float) throws {
        engine.mainMixerNode.outputVolume = volume
        try engine.start()
        node.play()
    }

    func add(_ samples: [Float], pause: TimeInterval) {
        let count = samples.count + Int(pause * format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let out = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(count)
        out.update(repeating: 0, count: count)
        samples.withUnsafeBufferPointer { if let base = $0.baseAddress { out.update(from: base, count: samples.count) } }
        waiting += 1
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.waiting -= 1 }
        }
    }

    func stop() {
        node.stop()
        engine.stop()
    }
}
