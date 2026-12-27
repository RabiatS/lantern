import AVFoundation

/// A voice that is on this device, free of AVFoundation so choosing one can be
/// tested without having any installed.
nonisolated struct VoiceOption: Identifiable, Equatable, Sendable {
    enum Quality: Int, Sendable {
        case basic = 1, enhanced, premium

        var label: String {
            switch self {
            case .basic: "Basic"
            case .enhanced: "Enhanced"
            case .premium: "Premium"
            }
        }
    }

    let id: String
    let name: String
    /// Such as "en-US".
    let language: String
    let quality: Quality

    /// "Premium, United States".
    var detail: String {
        let place = Locale.Language(identifier: language).region.flatMap { Locale.current.localizedString(forRegionCode: $0.identifier) }
        return [quality.label, place].compactMap(\.self).joined(separator: ", ")
    }

    private var tongue: Substring { language.prefix(2) }

    /// The voice for a line: the person's own choice when it speaks that
    /// language, else the most natural one here. Voices from the person's own
    /// country come first, so nobody's accent changes unless they ask.
    static func pick(from all: [VoiceOption], for language: String, chosen: String?) -> VoiceOption? {
        let fitting = all.filter { $0.tongue == language.prefix(2) }
        if let chosen, let own = fitting.first(where: { $0.id == chosen }) { return own }
        let near = fitting.filter { $0.language == language }
        guard let best = (near.isEmpty ? fitting : near).max(by: { $0.quality.rawValue < $1.quality.rawValue }) else { return nil }
        // Among basic voices the system knows its own default better.
        return best.quality == .basic ? nil : best
    }

    /// Every voice worth offering: no novelty, no old robotic ones, and no one's
    /// recorded Personal Voice.
    static func installed() -> [VoiceOption] {
        AVSpeechSynthesisVoice.speechVoices().compactMap { voice in
            guard voice.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice]),
                  !voice.identifier.contains(".eloquence."), !voice.identifier.contains("speech.synthesis.voice") else { return nil }
            // "Ava (Premium)": the quality is said beside it.
            let name = voice.name.replacing(/\s*\(.*\)$/, with: "")
            return VoiceOption(id: voice.identifier, name: name, language: voice.language, quality: Quality(rawValue: voice.quality.rawValue) ?? .basic)
        }
        .sorted { ($1.quality.rawValue, $0.name, $0.language) < ($0.quality.rawValue, $1.name, $1.language) }
    }
}
