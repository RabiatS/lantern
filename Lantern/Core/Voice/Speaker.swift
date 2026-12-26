import AVFoundation
import NaturalLanguage
import Observation
#if os(iOS)
import UIKit
#endif

/// Reads replies and steps out loud with a voice already on the device, for
/// when hands are busy or eyes are elsewhere. Works offline and sends nothing.
@Observable
final class Speaker {
    /// What is being read: a message, or a step screen. Nil when quiet.
    private(set) var reading: UUID?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let ears = SpeechEnd()
    /// The last thing in the queue. When it ends, the reading is over.
    @ObservationIgnored private var last: ObjectIdentifier?
    #if DEBUG
    /// Zero in tests, so they make no noise.
    @ObservationIgnored var volume: Float = 1
    #endif

    init() {
        synthesizer.delegate = ears
        ears.ended = { [weak self] utterance in
            // An old reading that was cut short reports late; ignore it.
            guard let self, utterance == self.last else { return }
            self.finish()
        }
    }

    /// Read these lines in order, with a breath between them.
    func read(_ lines: [String], as id: UUID, pause: TimeInterval = 0.7) {
        stop()
        let utterances = lines.map { line in
            let utterance = AVSpeechUtterance(string: line)
            utterance.voice = Self.voice(for: line)
            utterance.prefersAssistiveTechnologySettings = true
            // A little slower than conversation: these are instructions.
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
            utterance.postUtteranceDelay = pause
            #if DEBUG
            utterance.volume = volume
            #endif
            return utterance
        }
        guard let final = utterances.last else { return }
        final.postUtteranceDelay = 0
        #if os(iOS)
        // Heard even with the ring switch off: someone asked for it. Other
        // sound goes quieter meanwhile.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? session.setActive(true)
        UIApplication.shared.isIdleTimerDisabled = true
        #endif
        reading = id
        last = ObjectIdentifier(final)
        utterances.forEach(synthesizer.speak)
    }

    func stop() {
        guard reading != nil else { return }
        last = nil
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        reading = nil
        last = nil
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    /// The best voice on the device for the language the line is written in, so
    /// a Spanish phrase from Travel is not read as if it were English.
    private static func voice(for line: String) -> AVSpeechSynthesisVoice? {
        let own = AVSpeechSynthesisVoice.currentLanguageCode()
        let language = SpokenReply.language(of: line).flatMap { own.hasPrefix($0) ? nil : $0 } ?? own
        let fitting = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix(language) && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        // Voices a person downloaded sound far better than the built-in ones.
        if let better = fitting.filter({ $0.quality != .default }).max(by: { $0.quality.rawValue < $1.quality.rawValue }) { return better }
        return AVSpeechSynthesisVoice(language: language) ?? fitting.first
    }
}

/// Passes the end of each utterance back to the main actor.
nonisolated private final class SpeechEnd: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    /// Set once, before anything is spoken.
    var ended: @MainActor (ObjectIdentifier) -> Void = { _ in }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { report(utterance) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { report(utterance) }

    private func report(_ utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in ended(id) }
    }
}

/// A reply as someone would say it.
nonisolated enum SpokenReply {
    static func lines(of text: String) -> [String] {
        ReplyBlocks.parse(text).flatMap { block -> [String] in
            switch block {
            case .step(let step): [line(for: step, number: step.number)]
            case .text(let words): prose(words)
            }
        }
        .filter { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) }
    }

    static func line(for step: ReplyStep, number: Int) -> String {
        let parts = [step.head, step.detail].filter { !$0.isEmpty }.map(sentence)
        return tidy("Step \(number). " + parts.joined(separator: " "))
    }

    private static func prose(_ words: String) -> [String] {
        var inCode = false
        return words.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            // Code read aloud helps nobody.
            if line.hasPrefix("```") { inCode.toggle(); return nil }
            guard !inCode else { return nil }
            var plain = String(MarkdownLite.attributed(line).characters)
            if plain.hasPrefix("• ") { plain.removeFirst(2) }
            return tidy(plain)
        }
    }

    private static func sentence(_ words: String) -> String {
        guard let last = words.last else { return words }
        return ".!?:".contains(last) ? words : words + "."
    }

    /// "Call 911" is said digit by digit, never "nine hundred and eleven".
    private static func tidy(_ line: String) -> String {
        line.replacing(/(?i)\b(call|dial|ring|phone)\s+(\d)(\d)(\d)\b/) { "\($0.1) \($0.2) \($0.3) \($0.4)" }
    }

    /// Two-letter language code, only when it is clear. A few words are not enough.
    static func language(of line: String) -> String? {
        guard line.count >= 12 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(line)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value > 0.9 else { return nil }
        return best.key.rawValue
    }
}
