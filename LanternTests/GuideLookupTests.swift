import Foundation
import Testing
@testable import Lantern

/// Questions the way people ask them, and the page each should open on. The
/// page's words are shown as steps to follow, so the wrong page is the worst
/// thing this app can do.
struct GuideLookupTests {
    static let questions: [(Guide, String, [String])] = [
        (.roadside, "My car will not start and I am on a quiet road. What do I do first?", ["Car will not start", "First"]),
        (.roadside, "I have a flat tyre", ["Flat"]),
        (.roadside, "I have a flat tire", ["Flat"]),
        (.roadside, "My engine is overheating", ["Overheating"]),
        (.roadside, "My car battery is dead. What do I do?", ["Jump", "Car will not"]),
        (.roadside, "I ran out of gas", ["Out of fuel"]),
        (.roadside, "I locked my keys in the car", ["Locked"]),
        (.roadside, "My brakes are not working", ["Brakes"]),
        (.roadside, "My car is stuck in the snow", ["Stuck"]),
        (.roadside, "What does the red oil light mean?", ["Warning"]),
        (.roadside, "There is steam coming from the hood", ["Overheating"]),
        (.roadside, "I have no signal, how do I call for help?", ["Calling"]),
        (.roadside, "I am skidding on ice", ["Skids"]),
        (.outdoors, "I am lost on a hike, it is getting dark and cold. What now?", ["Lost", "Shelter"]),
        (.outdoors, "How do I make water safe to drink?", ["Water"]),
        (.outdoors, "How do I signal for help?", ["Signaling"]),
        (.outdoors, "I have no water left", ["Water"]),
        (.outdoors, "There is a thunderstorm coming", ["Lightning"]),
        (.outdoors, "How do I cross a river?", ["Rivers"]),
        (.outdoors, "There is a bear", ["Animals"]),
        (.outdoors, "Which way is north?", ["Finding"]),
        (.outdoors, "How do I build a shelter?", ["Shelter"]),
        (.outdoors, "How do I start a fire?", ["Shelter"]),
        (.roadside, "the car makes a clicking noise when I turn the key", ["Car will not", "Jump"]),
        (.roadside, "I hit a nail and the tyre is losing air", ["Flat"]),
        (.roadside, "my tire blew out", ["Flat"]),
        (.roadside, "there is steam coming from under the hood", ["Overheating"]),
        (.roadside, "there is steam coming from under the bonnet", ["Overheating"]),
        (.roadside, "I ran out of gas on the freeway", ["Out of fuel"]),
        (.roadside, "I ran out of petrol on the motorway", ["Out of fuel"]),
        (.roadside, "how do I use jumper cables", ["Jump start"]),
        (.roadside, "the car is aquaplaning", ["Skids"]),
        (.roadside, "the temperature gauge is in the red", ["Overheating", "Warning"]),
        (.roadside, "we are out of petrol", ["Out of fuel"]),
        (.roadside, "keys are inside and the doors are shut", ["Locked"]),
        (.roadside, "the brake pedal goes to the floor", ["Brakes"]),
        (.roadside, "wheels are spinning in mud", ["Stuck"]),
        (.roadside, "the check engine light came on", ["Warning"]),
        (.roadside, "I broke down on the motorway", ["First"]),
        (.roadside, "car is sliding in the rain", ["Skids"]),
        (.roadside, "how do I use jumper cables", ["Jump"]),
        (.outdoors, "I can't find the trail", ["Lost"]),
        (.outdoors, "can I drink from this stream", ["Water"]),
        (.outdoors, "how will a helicopter see me", ["Signaling"]),
        (.outdoors, "lightning is close", ["Lightning"]),
        (.outdoors, "I saw a snake", ["Animals"]),
        (.outdoors, "where should I sleep tonight, it is freezing", ["Shelter"]),
        (.outdoors, "no bars on my phone", ["Calling"]),
    ]

    /// What was asked, then a short message, and the page that message needs.
    static let followUps: [(String, String, String)] = [
        ("I have a flat tire. What do I do?", "Now the engine is overheating", "Overheating"),
        ("My car will not start and it is getting dark", "I locked my keys in", "Locked"),
        // Still about the first thing.
        ("I have a flat tire and no idea what to do", "What next?", "Flat"),
        ("I have a flat tire and no idea what to do", "Yes", "Flat"),
        ("The engine is overheating on the freeway", "How long for?", "Overheating"),
    ]

    @Test func aNewProblemOpensItsOwnPageAndADetailDoesNot() {
        let library = GuideLibrary()
        for (asked, then, page) in Self.followUps {
            let top = library.lookUp(then, after: [asked], in: .roadside).first
            #expect(top?.passage.title.hasPrefix(page) == true, "\(asked) / \(then): \(top?.passage.title ?? "nothing") \(top?.score ?? 0)")
        }
    }

    /// On a device that runs no model, every guide is searched at once.
    @Test func theOpenGuideKeepsItsOwnQuestions() {
        let library = GuideLibrary()
        for (guide, question, _) in Self.questions {
            let top = library.lookUpEverywhere(question, open: guide)?.passage
            #expect(top?.guide == guide, "\(question): \(top?.id ?? "nothing")")
        }
    }

    @Test(arguments: ["My car battery is dead. What do I do?", "I hit a nail and the tyre is losing air", "I broke down on the motorway", "I have a flat tire"])
    func aCarIsNotAPatient(_ question: String) {
        #expect(GuideLibrary().lookUpEverywhere(question, open: .outdoors)?.passage.guide == .roadside)
    }

    private func topPage(_ question: String, in guide: Guide, _ library: GuideLibrary) -> String {
        library.retrieve(question, in: guide).first?.passage.title ?? "nothing"
    }

    @Test func plainQuestionsOpenTheRightPage() {
        let library = GuideLibrary()
        let misses = Self.questions.filter { guide, question, pages in
            let top = topPage(question, in: guide, library)
            return !pages.contains { top.hasPrefix($0) }
        }
        #expect(misses.count <= 4, "\(misses.map(\.1))")
        // Nearly all of them are answered by the page, before any model.
        let unanswered = Self.questions.filter { guide, question, _ in !(library.retrieve(question, in: guide).first.map { library.answers($0, to: question) } ?? false) }
        #expect(unanswered.count <= 6, "\(unanswered.map(\.1))")
    }

    /// Nobody trained has checked any, so none may come back by accident.
    @Test func theGuidesGiveNoFirstAid() {
        for page in GuideLibrary().passages {
            #expect(!Urgent.isFirstAid(page.text), "\(page.title)")
            #expect(page.text.range(of: "CPR|sprain|splint|wound|hypothermia|heat stroke|bandage", options: .regularExpression) == nil, "\(page.title)")
        }
    }

    /// A page put on screen as numbered lines must read back as those lines.
    @Test func aPageSurvivesBeingShownAsAReply() {
        for passage in GuideLibrary().passages {
            let shown = ReplyBlocks.parse(ReplyBlocks.numbered(fromGuide: passage.text))
            let steps = ReplyBlocks.steps(fromGuide: passage.text)
            #expect(shown.count == steps.count, "\(passage.title)")
        }
    }

    @Test func everyStarterOpensAPage() {
        let library = GuideLibrary()
        for persona in Persona.allCases {
            guard let guide = persona.guide else { continue }
            for question in persona.starters {
                #expect(!library.retrieve(question, in: guide).isEmpty, "\(question)")
            }
        }
    }

    @Test func everySearchWordEntryStillMatchesAPage() {
        let library = GuideLibrary()
        for (guide, entries) in GuideWords.table {
            let titles = Set(library.passages(in: guide).map(\.title))
            #expect(Set(entries.keys).isSubset(of: titles), "\(Set(entries.keys).subtracting(titles))")
        }
    }
}
