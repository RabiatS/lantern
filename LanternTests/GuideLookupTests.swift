import Foundation
import Testing
@testable import Lantern

/// Questions the way people ask them, and the page each should open on. The
/// page's words are shown as steps to follow, so the wrong page is the worst
/// thing this app can do.
struct GuideLookupTests {
    static let questions: [(Guide, String, [String])] = [
        (.firstAid, "Someone has a deep cut on their hand that will not stop bleeding.", ["Severe"]),
        (.firstAid, "Someone has burned their hand", ["Burns"]),
        (.firstAid, "Someone is choking", ["Choking"]),
        (.firstAid, "My dad has chest pain and his arm hurts", ["Heart"]),
        (.firstAid, "She collapsed and is not breathing", ["Unresponsive and not"]),
        (.firstAid, "He is unconscious but still breathing", ["Unresponsive but"]),
        (.firstAid, "Her face is drooping and her speech is slurred", ["Stroke"]),
        (.firstAid, "A bee stung me", ["Bites"]),
        (.firstAid, "My throat is swelling after eating nuts", ["Severe allergic"]),
        (.firstAid, "My friend is having a fit", ["Seizure"]),
        (.firstAid, "I twisted my ankle", ["Sprains"]),
        (.firstAid, "I think my arm is broken", ["Broken"]),
        (.firstAid, "My nose will not stop bleeding", ["Nosebleed"]),
        (.firstAid, "My child swallowed bleach", ["Poisoning"]),
        (.firstAid, "He hit his head and is confused", ["Head"]),
        (.firstAid, "I cannot breathe and I lost my inhaler", ["Asthma"]),
        (.firstAid, "She fainted", ["Fainting"]),
        (.firstAid, "I got something in my eye", ["Eye"]),
        (.firstAid, "He is diabetic and shaking", ["Diabetic"]),
        (.firstAid, "I spilled boiling water on my leg", ["Burns"]),
        (.firstAid, "Someone took too many pills", ["Poisoning"]),
        (.firstAid, "He got too hot and is dizzy", ["Heat"]),
        (.firstAid, "I scraped my knee", ["Minor"]),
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
        (.outdoors, "My friend is shivering and confused", ["Hypothermia"]),
        (.outdoors, "There is a thunderstorm coming", ["Lightning"]),
        (.outdoors, "How do I cross a river?", ["Rivers"]),
        (.outdoors, "There is a bear", ["Animals"]),
        (.outdoors, "Which way is north?", ["Finding"]),
        (.outdoors, "How do I build a shelter?", ["Shelter"]),
        (.outdoors, "I twisted my ankle on the trail", ["Injuries"]),
        (.outdoors, "It is very hot and I feel dizzy", ["Heat"]),
        (.outdoors, "How do I start a fire?", ["Shelter"]),
        (.firstAid, "there's blood everywhere from his leg", ["Severe"]),
        (.firstAid, "grandma isn't breathing", ["Unresponsive and not"]),
        (.firstAid, "he stopped breathing", ["Unresponsive and not"]),
        (.firstAid, "she won't wake up but she's breathing fine", ["Unresponsive but"]),
        (.firstAid, "the baby has a grape stuck in his throat", ["Choking"]),
        (.firstAid, "I touched a hot pan", ["Burns"]),
        (.firstAid, "I think I'm having a heart attack", ["Heart"]),
        (.firstAid, "one side of his mouth is hanging down", ["Stroke"]),
        (.firstAid, "a dog bit my son", ["Bites"]),
        (.firstAid, "she ate peanuts and her lips are swelling", ["Severe allergic"]),
        (.firstAid, "he is shaking on the floor and his eyes rolled back", ["Seizure"]),
        (.firstAid, "I rolled my ankle playing football", ["Sprains"]),
        (.firstAid, "my wrist looks bent the wrong way after a fall", ["Broken"]),
        (.firstAid, "bloody nose", ["Nosebleed"]),
        (.firstAid, "my toddler drank cleaning fluid", ["Poisoning"]),
        (.firstAid, "she fell off a ladder and hit her head", ["Head"]),
        (.firstAid, "wheezing badly and no inhaler", ["Asthma"]),
        (.firstAid, "he fell in a frozen lake", ["Hypothermia"]),
        (.firstAid, "paper cut", ["Minor"]),
        (.firstAid, "my blood sugar is very low", ["Diabetic"]),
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
        (.outdoors, "my hands are numb and I can't stop shivering", ["Hypothermia"]),
        (.outdoors, "lightning is close", ["Lightning"]),
        (.outdoors, "I saw a snake", ["Animals"]),
        (.outdoors, "where should I sleep tonight, it is freezing", ["Shelter"]),
        (.outdoors, "I have a bad blister", ["Injuries"]),
        (.outdoors, "no bars on my phone", ["Calling"]),
    ]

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
    }

    @Test func askingHowToTreatSomethingOpensItsPage() {
        let library = GuideLibrary()
        let pages = ["burn": "Burns", "nosebleed": "Nosebleed", "sprained ankle": "Sprains", "broken arm": "Broken", "head injury": "Head", "bee sting": "Bites", "heat stroke": "Heat",
                     "seizure": "Seizure", "stroke": "Stroke", "heart attack": "Heart", "deep cut": "Severe", "small cut": "Minor", "hypothermia": "Hypothermia", "asthma attack": "Asthma", "shock": "Shock", "eye injury": "Eye"]
        for (problem, page) in pages {
            for question in ["How do you treat a \(problem)?", "What is the treatment for a \(problem)?", "first aid for a \(problem)", "How do I deal with a \(problem)?"] {
                let top = topPage(question, in: .firstAid, library)
                #expect(top.hasPrefix(page), "\(question) opened \(top)")
            }
        }
    }

    @Test func breathingAndNotBreathingNeverSwap() {
        let library = GuideLibrary()
        for question in ["She collapsed and is not breathing", "grandma isn't breathing", "he stopped breathing"] {
            #expect(topPage(question, in: .firstAid, library).contains("CPR"), "\(question)")
        }
        for question in ["He is unconscious but still breathing", "she won't wake up but she's breathing fine"] {
            #expect(topPage(question, in: .firstAid, library).contains("recovery"), "\(question)")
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
