import Foundation
import Testing
@testable import Lantern

/// Allergy and emergency phrases come from the app, never from a model.
struct PhrasebookTests {
    @Test func everyPhraseIsThereInEveryLanguage() throws {
        let table = try #require(Phrasebook.table)
        let wanted = Phrasebook.allergens.map(\.key) + ["anyFood", "smallAmount", "canIEat"]
        #expect(Set(table.allergies.keys) == Set(wanted))
        #expect(Set(table.emergencies.keys) == Set(Phrasebook.emergencies.map(\.key)))
        for (key, entry) in table.allergies.merging(table.emergencies, uniquingKeysWith: { a, _ in a }) {
            for language in Phrasebook.Language.allCases {
                #expect(!(entry[language.rawValue] ?? "").isEmpty, "\(key) in \(language.name)")
            }
            #expect(entry.count == Phrasebook.Language.allCases.count + 1, "\(key)")
        }
        // Two allergens must never share their words.
        for language in Phrasebook.Language.allCases {
            let words = table.allergies.values.compactMap { $0[language.rawValue] }
            #expect(Set(words).count == words.count, "\(language.name)")
        }
    }

    @Test(arguments: [
        ("How do I say I am allergic to nuts in Italian?", "it-IT", ["tree nuts", "peanuts"]),
        ("How do I say I\u{2019}m allergic to nuts in French?", "fr-FR", ["tree nuts", "peanuts"]),
        ("translate \"I have a peanut allergy\" to Japanese", "ja-JP", ["peanuts"]),
        ("I'm in Mexico, how do I tell the waiter I'm allergic to shrimp", "es-MX", ["shellfish"]),
        ("how do you say i am allergic to eggs and milk in german", "de-DE", ["milk", "eggs"]),
        ("What is the Korean for a sesame allergy, in Korean please", "ko-KR", ["sesame"]),
        ("how do I say I'm coeliac in Portuguese", "pt-BR", ["wheat"]),
        ("How do I tell a doctor in Spain I am allergic to penicillin?", "es-MX", ["penicillin"]),
        ("How do I say I am allergic to seafood in Mandarin?", "zh-CN", ["fish", "shellfish"]),
        ("How do I say I am allergic to brazil nuts in Japanese?", "ja-JP", ["tree nuts"]),
        ("How do I say I am allergic to tree nuts in German?", "de-DE", ["tree nuts"]),
        ("say I am allergic to peanut butter in Italian", "it-IT", ["peanuts"]),
        ("I live in Germany. How do I say I'm allergic to fish in Korean?", "ko-KR", ["fish"]),
        ("How do I say I am allergic to octopus in Japanese?", "ja-JP", ["octopus"]),
    ])
    func allergiesAreAnsweredFromTheApp(_ question: String, _ voice: String, _ foods: [String]) throws {
        let answer = try #require(Phrasebook.answer(to: question))
        #expect(answer.lines.allSatisfy { $0.voice == voice })
        for food in foods { #expect(answer.lines.contains { $0.english.contains(food) }, "\(food)") }
        #expect(answer.lines.count(where: { $0.english.hasPrefix("I have an allergy") }) == foods.count)
    }

    @Test(arguments: [
        ("How do I ask for a pharmacy in Spanish, politely?", "pharmacy"),
        ("how do I ask for an ambulance in French", "ambulance"),
        ("How do I ask for a doctor in Korean?", "doctor"),
        ("how do i say i can't breathe in german", "breathe"),
        ("What is the word for police in Italian", "police"),
        ("how do I shout for help in Japanese? say help", "Help"),
    ])
    func emergenciesAreAnsweredFromTheApp(_ question: String, _ english: String) throws {
        let answer = try #require(Phrasebook.answer(to: question))
        #expect(answer.lines.count == 1)
        #expect(answer.lines[0].english.contains(english))
    }

    @Test(arguments: [
        "Why do people get allergies?", "What are hospitals like in Japan?", "Tell me about becoming a doctor in Germany",
        "How do I say good morning in Italian?", "How do I order nuts in Spanish?", "I am not allergic to anything, how do I say that in French?",
        "Someone is having an allergic reaction", "How do I tell my boss about my allergy?", "What do I pack for France?",
        "How do I say my sister is a doctor in French?", "Write a story about a hospital in Spanish",
        "Write a short thank you note to my neighbor", "Help me with my homework",
    ])
    func otherQuestionsStillReachTheModel(_ question: String) {
        #expect(Phrasebook.answer(to: question) == nil)
    }

    @Test func itNeverGuesses() throws {
        // A language there is no phrase for.
        let thai = try #require(Phrasebook.answer(to: "How do I say I am allergic to nuts in Thai?"))
        #expect(thai.lines.isEmpty)
        #expect(thai.text.contains("Thai") && thai.text.contains("will not guess"))
        // No language at all, in Travel.
        let which = try #require(Phrasebook.answer(to: "How do I say I am allergic to nuts?", travelling: true))
        #expect(which.lines.isEmpty && which.text.hasPrefix("Which language"))
        // A food there is no phrase for: never another food's name.
        let kiwi = try #require(Phrasebook.answer(to: "How do I say I am allergic to kiwi in Italian?"))
        #expect(kiwi.note != nil)
        #expect(kiwi.lines.map(\.english) == ["I have a food allergy.", "Even a small amount is dangerous for me.", "Can I eat this?"])
        // Speaking Spanish does not make it the language asked for.
        let turkish = try #require(Phrasebook.answer(to: "I speak Spanish, how do I say I am allergic to eggs in Turkish?"))
        #expect(turkish.lines.isEmpty && turkish.text.contains("Turkish"))
        // One it knows and one it does not: it says so.
        let both = try #require(Phrasebook.answer(to: "How do I say I am allergic to nuts and kiwi in French?"))
        #expect(both.note?.contains("Not everything") == true && both.lines[0].english.contains("tree nuts"))
        #expect(try #require(Phrasebook.answer(to: "How do I say I am allergic to nuts and milk in French?")).note == nil)
        // An emergency is not a question about languages.
        #expect(Phrasebook.answer(to: "Tell me what to do for an allergic reaction", travelling: true) == nil)
        // For a child, the words still say "I".
        #expect(try #require(Phrasebook.answer(to: "How do I say my daughter is allergic to eggs in French?")).note?.contains("point to the person") == true)
        // Coconut and nutmeg are not nuts.
        #expect(try #require(Phrasebook.answer(to: "say I am allergic to coconut in French")).note != nil)
    }

    @Test func aShortFollowUpKeepsTheLanguage() throws {
        let first = "How do I say I am allergic to nuts in Italian?"
        let milk = try #require(Phrasebook.answer(to: "and milk?", after: [first]))
        #expect(milk.lines[0].voice == "it-IT" && milk.lines[0].english.contains("milk"))
        let japanese = try #require(Phrasebook.answer(to: "What about in Japanese?", after: [first]))
        #expect(japanese.lines[0].voice == "ja-JP" && japanese.lines[0].english.contains("nuts"))
        #expect(Phrasebook.answer(to: "Thank you", after: [first]) == nil)
        // The model once made up Italian for these two.
        let kiwi = try #require(Phrasebook.answer(to: "and kiwi?", after: [first]))
        #expect(kiwi.lines[0].voice == "it-IT" && kiwi.lines[0].english == "I have a food allergy.")
        let again = try #require(Phrasebook.answer(to: "Say it more politely", after: [first, "and milk?"]))
        #expect(again.lines[0].english.contains("tree nuts") && again.note?.contains("will not reword") == true)
        #expect(Phrasebook.answer(to: "and eggs?", after: ["How do I say good morning in Italian?"]) == nil)
        for line in Phrasebook.followUps(after: milk.lines) { #expect(Phrasebook.answer(to: line) != nil, "\(line)") }
    }

    @Test func aSavedChatKeepsItsPhrases() throws {
        var message = ChatMessage(role: .assistant, text: "x")
        #expect(try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message)).phrases == nil)
        message.phrases = Phrasebook.answer(to: "say I am allergic to eggs in French")?.lines
        #expect(try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message)) == message)
    }
}
