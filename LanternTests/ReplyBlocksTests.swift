import Foundation
import Testing
@testable import Lantern

struct ReplyBlocksTests {
    @Test func numberedLinesBecomeSteps() {
        let reply = "Stay calm.\n\n1. Press hard, directly on the cut. Use a clean cloth.\n2) Do not lift it to look.\n\nIs it soaking through?"
        #expect(ReplyBlocks.parse(reply) == [
            .text("Stay calm."),
            .step(ReplyStep(number: 1, head: "Press hard, directly on the cut.", detail: "Use a clean cloth.")),
            .step(ReplyStep(number: 2, head: "Do not lift it to look.", detail: "")),
            .text("Is it soaking through?"),
        ])
    }

    @Test func boldAndColonHeadsAreSplit() {
        #expect(ReplyBlocks.split("**Apply pressure**: use a clean cloth") == ("Apply pressure", "use a clean cloth"))
        #expect(ReplyBlocks.split("**Apply pressure:** use a cloth") == ("Apply pressure", "use a cloth"))
        #expect(ReplyBlocks.split("Shelter: get out of the wind") == ("Shelter", "Get out of the wind"))
    }

    @Test func aLongSentenceKeepsAllItsWords() {
        let long = "Keep pressing with the flat of your hand for at least ten full minutes without stopping to check on it"
        #expect(ReplyBlocks.split(long) == ("", long))
    }

    @Test func modelsThatWriteOneOnEveryLineAreCountedForThem() {
        #expect(ReplyBlocks.steps(in: "1. A step\n1. Another\n1. A third").map(\.number) == [1, 2, 3])
    }

    @Test func yearsPricesAndCodeAreNotSteps() {
        #expect(ReplyBlocks.steps(in: "2024. It was warm.\n3.50 is the price\n```\n1. in code\n2. in code\n```").isEmpty)
    }

    @Test func oneStepIsNotAWalkthrough() {
        #expect(ReplyBlocks.steps(in: "1. Only this").isEmpty)
    }

    @Test func nothingIsLostWhileStreaming() {
        let reply = "Hello **there\n1. Press"
        #expect(ReplyBlocks.parse(reply) == [.text("Hello **there"), .step(ReplyStep(number: 1, head: "Press", detail: ""))])
    }
}

struct WritingTests {
    @Test func halfWordsAndBareMarksWait() {
        #expect(ReplyBlocks.parse(writing: "Keep pres") == [.text("Keep")])
        #expect(ReplyBlocks.parse(writing: "Try:\n\n1. ") == [.text("Try:")])
        #expect(ReplyBlocks.parse(writing: "Try:\n\n- ") == [.text("Try:")])
        #expect(ReplyBlocks.parse(writing: "It was **very good** and **quite ") == [.text("It was **very good** and **quite**")])
    }

    @Test func aStepWaitsUntilItsOpeningIsSettled() {
        #expect(ReplyBlocks.parse(writing: "1. Press hard ") == [.step(ReplyStep(number: 1, head: "", detail: ""))])
        #expect(ReplyBlocks.parse(writing: "1. Press hard. Use ") == [.step(ReplyStep(number: 1, head: "Press hard.", detail: "Use"))])
        #expect(ReplyBlocks.parse(writing: "1. Press hard\n") == [.step(ReplyStep(number: 1, head: "Press hard", detail: ""))])
    }

    @Test func writingWithoutSpacesStillAppears() {
        #expect(ReplyBlocks.parse(writing: "傷口を強く押さえて") == [.text("傷口を強く押さえて")])
    }

    @Test func aHeadlineDoesNotChangeAsMoreArrives() {
        #expect(ReplyBlocks.split("Shelter: get out of the wind. Then rest").head == "Shelter")
    }
}

struct FollowUpTests {
    @Test func aYesOrNoQuestionGetsAnswersToTap() {
        #expect(FollowUps.after("Keep pressing.\n\nIs the cloth soaking through?", persona: .firstAid).first == "Yes")
    }

    @Test func otherQuestionsDoNot() {
        #expect(!FollowUps.asksYesOrNo("What colour is it?"))
        #expect(!FollowUps.asksYesOrNo("Is it red or white?"))
        #expect(!FollowUps.asksYesOrNo("Is it red? Tell me."))
        #expect(!FollowUps.asksYesOrNo("Keep going."))
    }

    @Test func everyHelperHasSomethingToOfferAndErrorsDoNot() {
        for persona in Persona.allCases {
            #expect(FollowUps.after("That is done now, and it worked well.", persona: persona).count >= 2)
        }
        #expect(FollowUps.after("(no reply: out of memory)", persona: .general).isEmpty)
        #expect(FollowUps.after("", persona: .general).isEmpty)
        #expect(FollowUps.after("Hello Sam.", persona: .general).isEmpty)
    }
}

struct EmergencyTests {
    @Test func numbersFollowTheRegion() {
        #expect(Emergency.number(region: "US") == "911")
        #expect(Emergency.number(region: "gb") == "999")
        #expect(Emergency.number(region: "AU") == "000")
        #expect(Emergency.number(region: "JP") == "119")
        #expect(Emergency.number(region: "FR") == "112")
        #expect(Emergency.number(region: nil) == "112")
    }

    @Test func everyGuidedHelperSaysWhenToCall() {
        for persona in Persona.allCases {
            #expect((Emergency.reason(for: persona) != nil) == (persona.guide != nil), "\(persona.title)")
        }
    }
}

struct SavedHelperTests {
    @Test func chatsFromBeforeHelpersWereSavedStillOpen() throws {
        var chat = Conversation(modelId: "m")
        chat.persona = .firstAid
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(chat)) as? [String: Any])
        #expect(json["persona"] as? String == "firstAid")
        json["persona"] = nil
        let old = try JSONDecoder().decode(Conversation.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.persona == nil)
        #expect(old.id == chat.id)
    }
}
