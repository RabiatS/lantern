import Foundation
import Testing
@testable import Lantern

struct NaturalVoiceTests {
    @Test func everyVoiceOfferedIsDownloaded() {
        let files = Set(NaturalVoice.bundle.files.map(\.target))
        for option in NaturalVoice.options { #expect(files.contains("voices/\(option.file).safetensors")) }
        #expect(files.contains(NaturalVoice.weights))
        #expect(NaturalVoice.bundle.files.allSatisfy { $0.sha256?.count == 64 })
    }

    @Test func theChoiceIsRespected() {
        #expect(NaturalVoice.option(chosen: nil)?.name == "Heart")
        #expect(NaturalVoice.option(chosen: "kokoro.bf_emma")?.name == "Emma")
        #expect(NaturalVoice.option(chosen: "com.apple.voice.premium.en-US.Ava") == nil)
    }

    @Test(arguments: [
        ("Boil 2.5 L at 100°C for 1-3 min 🔥", "Boil 2 point 5 liters at 100 degrees Celsius for 1 to 3 minutes"),
        ("It costs $3.50, or 50% off & free.", "It costs 3 dollars and 50 cents, or 50 percent off and free."),
        ("Meet at 3:30 or 4:00, 1,200 m away.", "Meet at 3 30 or 4 o'clock, 1200 meters away."),
        ("Use 1½ cups, 250 g and 5 ml.", "Use 1 and a half cups, 250 grams and 5 milliliters."),
        ("It is -5°F at https://a.co/x now", "It is minus 5 degrees Fahrenheit at a link now"),
        ("Call 9 1 1. Don't stop.", "Call 9 1 1. Don't stop."),
        ("A well-known first-aid step.", "A well-known first-aid step."),
    ]) func numbersAndSymbolsAreWrittenOut(_ written: String, _ said: String) {
        #expect(SpokenReply.spelled(written) == said)
    }

    @Test func breathsLoseNoWordsAndStayShort() {
        let library = GuideLibrary()
        for guide in Persona.allCases.compactMap(\.guide) {
            for passage in library.passages(in: guide) {
                for line in SpokenReply.lines(of: ReplyBlocks.numbered(fromGuide: passage.text)) {
                    let breaths = SpokenReply.breaths(of: line)
                    #expect(breaths.joined(separator: " ").split(whereSeparator: \.isWhitespace) == line.split(whereSeparator: \.isWhitespace))
                    #expect(breaths.allSatisfy { $0.count <= 110 })
                }
            }
        }
        #expect(SpokenReply.breaths(of: "Step 1. Press hard.") == ["Step 1. Press hard."])
        #expect(SpokenReply.breaths(of: "...").isEmpty)
    }
}
