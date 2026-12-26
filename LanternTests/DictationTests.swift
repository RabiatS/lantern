import Testing
@testable import Lantern

struct DictationTests {
    @Test func laterGuessesReplaceEarlierOnesAndSettledWordsStay() {
        var transcript = SpokenWords()
        transcript.hear("Some one", isFinal: false)
        transcript.hear("Someone is", isFinal: false)
        #expect(transcript.text == "Someone is")
        transcript.hear("Someone is choking.", isFinal: true)
        transcript.hear(" What do", isFinal: false)
        #expect(transcript.text == "Someone is choking. What do")
        transcript.hear(" What do I do?", isFinal: true)
        #expect(transcript.text == "Someone is choking. What do I do?")
    }

    @Test func spokenWordsFollowTypedOnes() {
        #expect(SpokenWords.join("", "Hello") == "Hello")
        #expect(SpokenWords.join("Is it ", " safe to eat?") == "Is it safe to eat?")
        #expect(SpokenWords.join("Is it safe?", "") == "Is it safe?")
    }

    @MainActor
    @Test func everyProblemSaysWhatToDo() {
        for problem in [Dictation.Problem.microphoneOff, .language, .needsNetworkOnce, .failed] {
            #expect(problem.message.contains("can") || problem.message.contains("Try again"))
        }
    }
}
