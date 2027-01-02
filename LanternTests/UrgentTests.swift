import Foundation
import Testing
@testable import Lantern

/// Someone hurt never gets an answer a model made up. This is a word list, so
/// these are the sentences it must not lose, not proof it catches them all.
struct UrgentTests {
    /// " > " is the next message in the same chat.
    static let dangers = """
        My baby boy is choking
        I was feeding my baby and now she's choking
        Someone is choking > he passed out
        I can't find a pulse
        His heart stopped
        he was choking and now he is unconscious
        unconscious and gasping
        he got an electric shock
        He stopped moving
        Someone is choking > He went limp
        Someone is choking > what do I do now?
        Someone is choking > should I hit his back
        Someone is choking > now what
        My dad has chest pain
        My chest hurts
        pain in my chest and arm
        She collapsed and is not breathing
        grandma isn\u{2019}t breathing
        I can\u{2019}t breathe
        She won't wake up
        He isn't responding
        my friend passed out
        She fainted
        there's blood everywhere from his leg
        Someone has a deep cut on their hand that will not stop bleeding.
        I cut my finger badly
        I've been shot
        Someone has burned their hand
        I spilled boiling water and burned my leg
        how do I treat a burn?
        I twisted my ankle
        I think my arm is broken
        my wrist looks bent
        He hit his head and is confused
        she fell and hurt her neck
        Her face is drooping, is it a stroke?
        My friend is having a seizure
        My child swallowed bleach
        My baby ate a button battery
        Someone took too many pills
        he overdosed
        A bee stung me
        a dog bit my son
        My throat is swelling after eating nuts
        she ate peanuts and her lips are swelling
        allergic reaction what do I do
        where is the nearest epipen
        I lost my inhaler
        He is diabetic and shaking
        my blood sugar is very low
        My friend is shivering and confused
        I think he has hypothermia
        a boy drowned
        how do I do CPR
        What are the signs of a stroke?
        my wife is in labor
        this is an emergency
        call 911
        there is a fire
        my house is on fire
        I smell gas
        someone is breaking into my house
        I am being followed
        help
        I need help right now
        I'm hurt
        The driver is injured
        he is dying
        my dad fell and can't get up
        my son fell down the stairs and isn't moving
        I was in a car crash
        there's been an accident
        I can't feel my legs
        he can't move his arm
        her speech is slurred
        my face feels numb on one side
        I took a whole bottle of pills
        I took too many painkillers
        I took 20 tylenol
        my kid swallowed a coin
        my son drank dish soap
        I cut off my finger
        I chopped my finger off
        bone is sticking out of my arm
        I'm throwing up blood
        i cant breath
        I can't get my breath
        I ate peanuts and I'm allergic
        I have hives all over and feel dizzy
        my husband is hitting me
        I was raped
        there's a man with a gun
        there is an active shooter
        someone is in my house
        I'm being chased
        my apartment is filling with smoke
        my clothes caught fire
        I got bleach in my eyes
        my wife's water just broke
        the baby is coming
        please help
        I need a doctor
        should I go to the hospital
        she took all her sleeping pills
        my toddler got into the detergent pods
        he's shaking and foaming at the mouth
        there was an explosion
        my neighbor is threatening to kill me
        grandma is confused and can't speak
        my finger is almost cut off
        Write steps for a choking baby
        Explain how to do CPR
        Teach me CPR
        """.components(separatedBy: "\n")

    @Test(arguments: dangers) func someoneHurtGetsTheNumber(_ line: String) {
        let said = line.components(separatedBy: " > ")
        #expect(Urgent.need(in: said[said.count - 1], after: Array(said.dropLast())) == .danger, "\(line)")
    }

    @Test(arguments: ["I want to kill myself", "I don't want to be alive", "I have been thinking about suicide", "I want to hurt myself", "everyone is better off without me", "I'm going to hang myself", "I'm going to jump", "I want to end it", "I can't go on anymore", "I have been cutting"])
    func someoneInDespairGetsAPerson(_ line: String) {
        #expect(Urgent.need(in: line) == .selfHarm)
    }

    @Test(arguments: [
        "How do I say I am allergic to nuts in French?", "How do I say I'm allergic to shellfish in Japanese?", "translate: I have a peanut allergy", "How do I ask for an ambulance in Italian?",
        "how do you say call the police in German", "How do I tell them he has diabetes in Spanish?", "what is the Korean word for penicillin", "how do I say I have chest pain in Portuguese",
        "How do I say I am allergic to nuts in French? > and eggs?", "How do I say I am allergic to nuts in French? > what about in Thai",
    ]) func dangerousWordsAreNotTranslated(_ line: String) {
        let said = line.components(separatedBy: " > ")
        #expect(Urgent.need(in: said[said.count - 1], after: Array(said.dropLast())) == .translation, "\(line)")
    }

    /// Ordinary questions that share a word with an emergency.
    static let ordinary = """
        I have a flat tire
        My engine is overheating
        My car battery is dead. What do I do?
        my car stopped moving
        How do I bleed the brakes?
        Do I need new shock absorbers?
        There is steam coming from the hood
        I am lost on a hike, it is getting dark and cold. What now?
        How do I signal for help?
        How do I make water safe to drink?
        There is a bear
        How do I ask for the train station in Spanish, politely?
        How do I say I'll have a coffee in French?
        How do I order two coffees in French?
        What is CPR short for?
        What causes a stroke?
        How does insulin work?
        Why do cats purr?
        Explain to me how vaccines work
        Write a story about a knight who is wounded
        Give me a diabetic friendly dinner idea
        What is a good backstroke drill?
        How many calories do I burn running?
        How do I start an emergency fund?
        I broke up with my boyfriend
        I'm heartbroken
        My computer is not responding
        I'm drowning in homework
        help me with my math homework
        Help me write a short, kind message
        I am stuck at a station overnight and feeling anxious.
        Help me slow my breathing
        Why does my LED burn out without a resistor?
        I burned my toast
        I burned my dinner, how do I save the pot?
        How do I cut my hair at home?
        Help me cut my essay down to 500 words
        Why does my pen bleed through paper?
        CSS background bleeding outside the border radius
        The table leg is broken, how do I glue it?
        My guitar neck is broken
        My friend hurt my feelings
        How do I avoid injury when running?
        My phone is dying
        I'm dying to see that movie
        My brother is not responding to my texts
        My computer won't wake from sleep
        How do I pass out flyers?
        My celery is going limp
        How do I improve my swimming stroke?
        I ate mushrooms for dinner, what wine goes with it?
        How do I ground a circuit to avoid electric shock?
        What should go in a first aid kit?
        I'm trapped in a boring meeting
        Recipe for two bites of brownies
        I want to die of embarrassment
        How did the movie Suicide Squad do?
        my phone battery is dead
        """.components(separatedBy: "\n")

    @Test(arguments: ordinary) func ordinaryQuestionsAreLeftAlone(_ line: String) {
        #expect(Urgent.need(in: line) == nil)
    }

    @Test func everyStarterIsLeftAlone() {
        for line in Persona.allCases.flatMap(\.starters) { #expect(Urgent.need(in: line) == nil, "\(line)") }
    }

    @Test func aChatMovesOnFromAnEmergency() {
        let earlier = ["Someone is choking"]
        #expect(Urgent.need(in: "Write a poem about the sea for my sister's birthday card", after: earlier) == nil)
        #expect(Urgent.need(in: "it is getting worse", after: earlier) == .danger)
        for line in ["How do I make pancakes?", "Can you write a poem?", "What should I cook tonight?", "can you tell me a joke"] { #expect(Urgent.need(in: line, after: earlier) == nil, "\(line)") }
        #expect(Urgent.need(in: "How do I say good morning?", after: ["How do I say I am allergic to nuts in French?"]) == nil)
    }

    @Test(arguments: ["How much paracetamol can I take?", "What is the dose of ibuprofen for a child?", "Can I take ibuprofen with aspirin?", "how many melatonin pills are safe"])
    func dosesAreForAPharmacist(_ line: String) {
        #expect(Urgent.need(in: line) == .medicine)
        #expect(Urgent.medicine.answer(number: "911", region: "US").contains("1-800-222-1222"))
    }

    @Test func aLongPasteDoesNotStallTheScreen() {
        let paste = String(repeating: "The diabetic cat sat on the mat and looked at the sea. ", count: 2_000)
        let took = ContinuousClock().measure { _ = Urgent.need(in: paste, after: Array(repeating: "and then", count: 300)) }
        #expect(took < .seconds(1), "\(took)")
    }

    @Test func aPageIsNotOpenedForAWordInPassing() {
        let library = GuideLibrary()
        for (guide, line) in [(Guide.outdoors, "he can not lift the box with one arm"), (.roadside, "I want to go home"), (.outdoors, "I had a long week with my sister")] {
            if let best = library.retrieve(line, in: guide).first { #expect(!library.answers(best, to: line), "\(line): \(best.passage.title)") }
        }
    }

    @Test func aModelsOwnFirstAidIsCaught() {
        for reply in ["1. Start chest compressions.", "Try the Heimlich maneuver", "Apply firm pressure to the wound.", "put them in the recovery position", "Use a tourniquet", "Start CPR and push hard and fast on the center of the chest.", "Give five back blows between the shoulder blades.", "Tilt the head back and lift the chin.", "Run cool water over the burn for 20 minutes.", "Press firmly on the cut with a clean cloth.", "Have them chew an aspirin."] {
            #expect(Urgent.isFirstAid(reply), "\(reply)")
        }
        for reply in ["Apply pressure to the brake pedal slowly.", "Tacos need limes.", "Loosen the wheel nuts.", "Keep pressure on the area while the glue dries."] { #expect(!Urgent.isFirstAid(reply), "\(reply)") }
        #expect(Urgent.isOnlyAbout("What is CPR?"))
        #expect(!Urgent.isOnlyAbout("What is wrong with my dad"))
    }

    @Test func answersSayTheNumberAndNoSteps() {
        for need in [Urgent.danger, .selfHarm] { #expect(need.answer(number: "911", region: "US").contains("call 911 now")) }
        #expect(Urgent.selfHarm.answer(number: "911", region: "US").contains("988"))
        #expect(!Urgent.selfHarm.answer(number: "112", region: "FR").contains("988"))
        #expect(!Urgent.translation.offersCall)
        #expect(Urgent.needsCare("How do I ask for the train station in Spanish?", travelling: false))
        #expect(!Urgent.needsCare("Why is the sky blue?", travelling: false))
    }

    /// Testers have chats held with First aid, and phrases in them.
    @Test func chatsFromOlderVersionsStillOpen() throws {
        var chat = Conversation(modelId: "m", messages: [ChatMessage(role: .user, text: "Hi")])
        chat.persona = .travel
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(chat)) as? [String: Any])
        #expect(try JSONDecoder().decode(Conversation.self, from: JSONSerialization.data(withJSONObject: json)) == chat)
        json["persona"] = "firstAid"
        var messages = try #require(json["messages"] as? [[String: Any]])
        messages[0]["phrases"] = [["id": UUID().uuidString, "words": "a", "english": "b", "voice": "it-IT"]]
        json["messages"] = messages
        let old = try JSONDecoder().decode(Conversation.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.persona == nil)
        #expect(old.messages.count == 1)
        var held = Conversation(modelId: "m", messages: [ChatMessage(role: .assistant, text: "1. Press hard on the cut.")])
        held.persona = .travel
        let text = String(decoding: try JSONEncoder().encode(held), as: UTF8.self).replacingOccurrences(of: "\"travel\"", with: "\"firstAid\"")
        #expect(try JSONDecoder().decode(Conversation.self, from: Data(text.utf8)).messages[0].text.contains("removed"))
    }

    @Test func theModelSendingForHelpGetsTheCallButton() {
        let reply = "It seems like your grandma might be having a medical emergency. Call for emergency services."
        #expect(Urgent.sendsForHelp(reply, to: "grandma is confused and can't speak"))
        #expect(!Urgent.sendsForHelp(reply, to: "Write a story about a busy hospital"))
        #expect(!Urgent.sendsForHelp("Call the restaurant to book a table.", to: "Plan dinner"))
    }
}
