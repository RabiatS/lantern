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
    /// Where the natural voices are, once downloaded.
    @ObservationIgnored var naturalFolder: () -> URL? = { nil }
    @ObservationIgnored var isModelBusy: () -> Bool = { false }
    @ObservationIgnored private let natural = NaturalSpeaker()
    @ObservationIgnored private var player: NaturalPlayer?
    @ObservationIgnored private var work: Task<Void, Never>?
    /// The voice picked in Settings, or nil for the best one here. If it is
    /// ever removed from the device, the best one steps in.
    var chosenVoice = UserDefaults.standard.string(forKey: "lantern.voice") {
        didSet { UserDefaults.standard.set(chosenVoice, forKey: "lantern.voice") }
    }

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let ears = SpeechEnd()
    /// The last thing in the queue. When it ends, the reading is over.
    @ObservationIgnored private var last: ObjectIdentifier?
    #if DEBUG
    /// Zero in tests, so they make no noise.
    @ObservationIgnored var volume: Float = 1
    @ObservationIgnored private(set) var lastWasNatural = false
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
        guard !lines.isEmpty else { return }
        openSession()
        reading = id
        if let folder = naturalFolder(), let voice = NaturalVoice.option(chosen: chosenVoice), canUseNatural(for: lines) {
            readNaturally(lines, as: id, pause: pause, voice: voice, folder: folder)
        } else {
            readWithSystemVoice(lines, pause: pause)
        }
    }

    /// Say one line in the language it is written in, a little slower.
    func say(_ words: String, voice language: String, as id: UUID) {
        stop()
        openSession()
        reading = id
        let utterance = AVSpeechUtterance(string: words)
        utterance.voice = VoiceOption.pick(from: VoiceOption.installed(), for: language, chosen: nil)
            .flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: language)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.85
        #if DEBUG
        lastWasNatural = false
        utterance.volume = volume
        #endif
        last = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    /// The natural voices know English only, and need the graphics chip to
    /// themselves and some room.
    private func canUseNatural(for lines: [String]) -> Bool {
        guard !isModelBusy(), !lines.contains(where: { !(SpokenReply.language(of: $0) ?? "en").hasPrefix("en") }) else { return false }
        let device = DeviceCapability.current()
        guard !device.isSimulator, device.hasMetal, device.hasAppleGPU else { return false }
        return device.availableMemory <= 0 || device.availableMemory > NaturalVoice.workingBytes
    }

    private func readNaturally(_ lines: [String], as id: UUID, pause: TimeInterval, voice: NaturalVoice.Option, folder: URL) {
        let player = NaturalPlayer()
        self.player = player
        #if DEBUG
        lastWasNatural = true
        #endif
        let earlier = work
        work = Task { [natural] in
            await earlier?.value
            var done = 0
            do {
                try Task.checkCancellation()
                #if DEBUG
                try player.start(volume: volume)
                #else
                try player.start(volume: 1)
                #endif
                for line in lines {
                    let breaths = SpokenReply.breaths(of: SpokenReply.spelled(line))
                    for (index, breath) in breaths.enumerated() {
                        // Two pieces ahead is plenty. Racing further only makes heat.
                        while player.waiting > 2 {
                            guard player.isRunning else { throw CancellationError() }
                            try await Task.sleep(for: .milliseconds(100))
                        }
                        let sound = try await natural.sound(for: breath, voice: voice, folder: folder)
                        try Task.checkCancellation()
                        player.add(sound, pause: index == breaths.count - 1 ? pause * 0.4 : 0)
                    }
                    done += 1
                }
                while player.waiting > 0, player.isRunning { try await Task.sleep(for: .milliseconds(100)) }
                if reading == id, self.player === player { finish() }
            } catch is CancellationError {
                if reading == id, self.player === player { finish() }
            } catch {
                // Say the rest with a voice that cannot fail this way.
                while player.waiting > 0, player.isRunning, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
                guard reading == id, self.player === player else { return }
                player.stop()
                self.player = nil
                readWithSystemVoice(Array(lines.dropFirst(done)), pause: pause)
            }
        }
    }

    /// Returns once nothing of the natural voice is still being worked out.
    func settle() async {
        if player == nil { await work?.value }
    }

    /// Give its memory back.
    func forgetNaturalVoice() async {
        if player != nil { stop() }
        await work?.value
        await natural.forget()
    }

    private func openSession() {
        #if os(iOS)
        // Heard even with the ring switch off: someone asked for it. Other
        // sound goes quieter meanwhile.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? session.setActive(true)
        UIApplication.shared.isIdleTimerDisabled = true
        #endif
    }

    private func readWithSystemVoice(_ lines: [String], pause: TimeInterval) {
        #if DEBUG
        lastWasNatural = false
        #endif
        let all = VoiceOption.installed()
        let utterances = lines.map { line in
            let utterance = AVSpeechUtterance(string: line)
            utterance.voice = voice(for: line, among: all)
            utterance.prefersAssistiveTechnologySettings = true
            // A little slower than conversation: these are instructions.
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
            utterance.postUtteranceDelay = pause
            #if DEBUG
            utterance.volume = volume
            #endif
            return utterance
        }
        guard let final = utterances.last else { return finish() }
        final.postUtteranceDelay = 0
        last = ObjectIdentifier(final)
        utterances.forEach(synthesizer.speak)
    }

    func stop() {
        guard reading != nil else { return }
        last = nil
        work?.cancel()
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        reading = nil
        last = nil
        player?.stop()
        player = nil
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    /// The best voice on the device for the language the line is written in, so
    /// a Spanish phrase from Travel is not read as if it were English.
    private func voice(for line: String, among all: [VoiceOption]) -> AVSpeechSynthesisVoice? {
        let own = AVSpeechSynthesisVoice.currentLanguageCode()
        let language = SpokenReply.language(of: line).flatMap { own.hasPrefix($0) ? nil : $0 } ?? own
        if let best = VoiceOption.pick(from: all, for: language, chosen: chosenVoice),
           let voice = AVSpeechSynthesisVoice(identifier: best.id) { return voice }
        return AVSpeechSynthesisVoice(language: language)
            ?? all.first { $0.language.hasPrefix(language) }.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) }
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

    /// A line in pieces short enough to say in one breath. The natural voice is
    /// at its best, and uses least memory, at around a sentence.
    static func breaths(of line: String, longest: Int = 110, shortest: Int = 45) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = line
        var pieces: [String] = []
        for range in tokenizer.tokens(for: line.startIndex ..< line.endIndex) {
            var rest = Substring(line[range].trimmingCharacters(in: .whitespacesAndNewlines))
            while rest.count > longest {
                let window = rest.prefix(longest)
                let cut = window.dropFirst(shortest).lastIndex { ",;:".contains($0) } ?? window.lastIndex(of: " ") ?? window.index(before: window.endIndex)
                pieces.append(String(rest[...cut]).trimmingCharacters(in: .whitespaces))
                rest = rest[rest.index(after: cut)...].drop(while: \.isWhitespace)
            }
            guard !rest.isEmpty else { continue }
            // "Step 2." alone sounds clipped: it goes with what follows.
            if let before = pieces.last, before.count < shortest, before.count + rest.count < longest {
                pieces[pieces.count - 1] = before + " " + rest
            } else {
                pieces.append(String(rest))
            }
        }
        return pieces.filter { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) }
    }

    /// Numbers and symbols written out, for the natural voice, which reads
    /// "2.5 L at 100°C" as noise. Apple's voices do this for themselves.
    static func spelled(_ words: String) -> String {
        var text = words
        text = text.replacing(/https?:\/\/\S+|www\.\S+/, with: "a link")
        text = text.replacing(/(\d),(?=\d{3})/) { "\($0.1)" }
        text = text.replacing(/(\d)\s*[-–]\s*(?=\d)/) { "\($0.1) to " }
        text = text.replacing(/[-−](?=\d)/, with: "minus ")
        text = text.replacing(/([$£€])(\d+)(?:\.(\d\d))?\b/) { match in
            let (unit, small) = match.1 == "$" ? ("dollars", "cents") : match.1 == "£" ? ("pounds", "pence") : ("euros", "cents")
            return "\(match.2) \(unit)" + (match.3.map { $0 == "00" ? "" : " and \(Int($0) ?? 0) \(small)" } ?? "")
        }
        text = text.replacing(/(\d{1,2}):(\d\d)\b/) { $0.2 == "00" ? "\($0.1) o'clock" : $0.2.hasPrefix("0") ? "\($0.1) oh \($0.2.dropFirst())" : "\($0.1) \($0.2)" }
        text = text.replacing(/(\d+)\.(\d+)/) { "\($0.1) point " + $0.2.map(String.init).joined(separator: " ") }
        for (fraction, said) in [("½", "a half"), ("¼", "a quarter"), ("¾", "three quarters")] {
            text = text.replacing(try! Regex("(\\d)\\s*" + fraction, as: (Substring, Substring).self)) { "\($0.1) and \(said)" }.replacing(fraction, with: said)
        }
        for (unit, said) in units {
            text = text.replacing(try! Regex("(\\d|half|quarter|quarters)\\s*" + unit + "(?![A-Za-z])", as: (Substring, Substring).self)) { "\($0.1) \(said)" }
        }
        for (symbol, said) in [("%", " percent"), ("&", " and "), ("@", " at "), ("+", " plus "), ("=", " equals "), ("×", " times "), ("÷", " divided by "), ("/", " or "), ("°", " degrees"), ("~", " about "), ("→", ", "), ("—", ", "), ("#", " number ")] {
            text = text.replacing(symbol, with: said)
        }
        // Anything left that is not writing, such as emoji, has no sound.
        text = String(text.filter { $0.isLetter || $0.isNumber || $0.isWhitespace || ".,;:!?'’\"“”()-".contains($0) })
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let units = [
        ("°\\s*C", "degrees Celsius"), ("°\\s*F", "degrees Fahrenheit"), ("km/h", "kilometers an hour"), ("mph", "miles an hour"),
        ("km", "kilometers"), ("cm", "centimeters"), ("mm", "millimeters"), ("m", "meters"), ("ft", "feet"),
        ("kg", "kilograms"), ("mg", "milligrams"), ("g", "grams"), ("lbs?", "pounds"), ("oz", "ounces"),
        ("ml", "milliliters"), ("mL", "milliliters"), ("[lL]", "liters"), ("tbsp", "tablespoons"), ("tsp", "teaspoons"),
        ("hrs?", "hours"), ("mins?", "minutes"), ("secs?", "seconds"),
    ]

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
