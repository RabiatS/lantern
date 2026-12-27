import Foundation
import Testing
@testable import Lantern

struct SpokenReplyTests {
    @Test func stepsAreAnnouncedAndMarksAreNot() {
        let reply = "**Stay calm.**\n\n1. **Press hard**: use a clean cloth\n2. Do not lift it to look. Add more cloth.\n\n- Keep them *warm*\n```\nlet x = 1\n```"
        #expect(SpokenReply.lines(of: reply) == [
            "Stay calm.",
            "Step 1. Press hard. use a clean cloth.",
            "Step 2. Do not lift it to look. Add more cloth.",
            "Keep them warm",
        ])
    }

    @Test func emergencyNumbersAreSaidDigitByDigit() {
        #expect(SpokenReply.lines(of: "Call 911 now. Push 120 times a minute.") == ["Call 9 1 1 now. Push 120 times a minute."])
    }

    @Test func everyGuidePageCanBeReadWithNothingLeftOut() {
        let library = GuideLibrary()
        for persona in Persona.allCases {
            guard let guide = persona.guide else { continue }
            for passage in library.passages(in: guide) {
                let steps = ReplyBlocks.steps(fromGuide: passage.text)
                let lines = SpokenReply.lines(of: ReplyBlocks.numbered(fromGuide: passage.text))
                #expect(lines.count == steps.count, "\(passage.title)")
                for (line, step) in zip(lines, steps) {
                    let said = Set(line.lowercased().split { !$0.isLetter })
                    let missing = Set(step.sentence.lowercased().split { !$0.isLetter }).subtracting(said)
                    #expect(missing.isEmpty, "\(passage.title): \(missing)")
                }
            }
        }
    }

    @Test func otherLanguagesAreNoticedOnlyWhenClear() {
        #expect(SpokenReply.language(of: "¿Dónde está la farmacia más cercana, por favor?") == "es")
        #expect(SpokenReply.language(of: "Farmacia") == nil)
    }
}

@MainActor
struct SpeakerTests {
    @Test(.timeLimit(.minutes(1))) func itEndsByItselfAndStopsWhenAsked() async throws {
        let speaker = Speaker()
        speaker.volume = 0
        let first = UUID(), second = UUID()
        speaker.read(["A long line that will be cut off before it is done."], as: first)
        #expect(speaker.reading == first)
        speaker.read(["Hi.", "Yes."], as: second, pause: 0)
        #expect(speaker.reading == second)
        // The first reading's late ending must not end the second.
        try await Task.sleep(for: .milliseconds(150))
        #expect(speaker.reading == second)
        let started = ContinuousClock.now
        while speaker.reading != nil, ContinuousClock.now - started < .seconds(20) { try await Task.sleep(for: .milliseconds(50)) }
        #expect(speaker.reading == nil, "it should finish by itself")
        speaker.read(["Another line."], as: first)
        speaker.stop()
        #expect(speaker.reading == nil)
    }
}

struct VoiceOptionTests {
    private let basic = VoiceOption(id: "sam", name: "Samantha", language: "en-US", quality: .basic)
    private let ava = VoiceOption(id: "ava", name: "Ava", language: "en-US", quality: .premium)
    private let zoe = VoiceOption(id: "zoe", name: "Zoe", language: "en-US", quality: .enhanced)
    private let serena = VoiceOption(id: "serena", name: "Serena", language: "en-GB", quality: .premium)
    private let monica = VoiceOption(id: "monica", name: "Monica", language: "es-ES", quality: .enhanced)

    private func pick(_ all: [VoiceOption], _ language: String = "en-US", chosen: String? = nil) -> String? {
        VoiceOption.pick(from: all, for: language, chosen: chosen)?.id
    }

    @Test func aDownloadedVoiceIsUsedByItself() {
        #expect(pick([basic]) == nil, "the system picks among basic ones")
        #expect(pick([basic, zoe, ava]) == "ava")
        #expect(pick([basic, serena]) == nil, "no change of accent unless asked")
    }

    @Test func theChosenVoiceWinsInItsOwnLanguageOnly() {
        let all = [basic, ava, serena, monica]
        #expect(pick(all, chosen: "serena") == "serena")
        #expect(pick(all, "es", chosen: "serena") == "monica")
        #expect(pick([basic, ava], chosen: "serena") == "ava", "removed from the device")
    }
}
