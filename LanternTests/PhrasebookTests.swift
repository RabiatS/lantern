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

    /// A conversation, and what the last question gets: the English of the lines
    /// that must be there, shortened, in one language; "none" for a plain
    /// statement that there is no phrase; "model" for everything else.
    @Test(arguments: [
        // Not about words to say.
        "Why do people get allergies? = model", "What are hospitals like in Japan? = model", "Tell me about becoming a doctor in Germany = model",
        "How do I say good morning in Italian? = model", "How do I order nuts in Spanish? = model", "What do I pack for France? = model",
        "Someone is having an allergic reaction = model", "How do I tell my boss about my allergy? = model", "Help me with my homework = model",
        "How do I say my sister is a doctor in French? = model", "Write a story about a hospital in Spanish = model", "what should I eat in Japan if I'm allergic to fish? = model",
        "Write a short thank you note to my neighbor = model", "How do I say I want to be a doctor in Spanish? = model", "How do I say the hospital is closed in Spanish? = model",
        "How do I say I broke my phone in Spanish? = model", "How do I ask for the emergency exit in French? = model", "How do I say I'm vegetarian in Italian? = model",
        // What to do is for the guides and the model, wherever they are.
        "I'm in Spain, how do you stop severe bleeding? = model", "I'm in Spain and my friend is choking, how do you help him? = model",
        "I'm in Thailand, tell me what to do for an allergic reaction = model", "travel: Tell me what to do, my friend is choking = model",
        "travel: How do you treat a burn? = model", "travel: Tell me what to do for an allergic reaction = model", "Can you tell me the emergency number in Spain? = model",
        "Can you tell me how to avoid food poisoning in Mexico? = model", "Can you tell me the emergency number in Thailand? = model",
        "Explain what to eat in Vietnam with a peanut allergy = model", "travel: How do I tell my boss I have a fever? = model",
        "I'm pregnant, can you tell me if it's safe to eat sushi in Japan? = model",
        // No phrase, said plainly.
        "How do I say I am allergic to nuts in Thai? = none", "I speak Spanish, how do I say I am allergic to eggs in Turkish? = none", "travel: How do I say I am allergic to nuts? = none",
        "How do I ask for an ambulance in Thai? = none", "I'm in Thailand, how do I say I am allergic to peanuts? = none", "How do I ask for a doctor in Vietnam? = none",
        "How do I ask for an ambulance in Turkey? = none", "How do I ask for a doctor in the Netherlands? = none", "How do I ask for an ambulance in Bangkok? = none",
        "How do I say I'm allergic to eggs in Tagalog? = none", "How do I say I'm allergic to eggs in Haitian Creole? = none", "what's the Thai for peanut allergy = none",
        "How do I ask for a doctor in Vietnam? I live in Germany = none", "How do I say I can't eat nuts in Thai? = none",
        // Turned down, so never the line that asks for it.
        "How do I say I don't need an ambulance in French? = none", "how do I say don't call the police in Spanish = none", "How do I say I am not diabetic in German? = none",
        "How do I say we no longer need a doctor in Italian? = none", "How do I say you shouldn't call the police in Spanish? = none",
        "How do I say you won't need to call an ambulance in French? = none", "How do I say I wasn't having chest pain in Spanish? = none", "How do I say avoid calling the police in Spanish? = none",
        "How do I say I'm not allergic to milk, only to eggs, in French? = none", "How do I say I don't have a peanut allergy in French? = none", "How do I say I'm not intolerant to milk in French? = none",
        // A "not" that belongs to something else.
        "How do I say he is not responding, call an ambulance in French? = French: ambulance", "How do I say he is not responding call an ambulance in French? = French: ambulance",
        "How do I say my wife is not waking up, please call an ambulance in Italian? = Italian: ambulance", "How do I say there is no pulse, call an ambulance in French? = French: ambulance",
        "How do I say I can't stop the bleeding, call an ambulance in Spanish? = Spanish: ambulance", "How do I say I don't have my EpiPen, call an ambulance in French? = French: ambulance",
        "How do I say I don't feel well, I need a doctor in Spanish? = Spanish: doctor", "How do I say the bleeding won't stop in French? = French: ambulance",
        // Trouble there is no line for calls for help.
        "How do I say I am having a stroke in French? = French: ambulance, doctor", "How do I say he is not breathing in German? = German: ambulance", "How do I say he is unresponsive in Spanish? = Spanish: ambulance",
        "How do I say I am having a heart attack in Spanish? = Spanish: chest pain, ambulance", "How do I say I have difficulty breathing in Spanish? = Spanish: cannot breathe",
        "How do I say I can't breathe, call an ambulance in Italian? = Italian: cannot breathe, ambulance", "How do I say \"help me\" in French? = French: Help",
        "Spanish for ambulance = Spanish: ambulance", "I need an ambulance in French = French: ambulance", "How do I say ambulance in Korean? = Korean: ambulance",
        "What is the Italian for I'm allergic to nuts = Italian: tree nuts, peanuts", "How do I say I'm alergic to eggs in Italian? = Italian: eggs",
        "How do I say does this contain nuts in Italian? = Italian: peanuts", "How do I say I must avoid nuts in Italian? = Italian: peanuts",
        // A fruit, a bean and a country are not the language asked for.
        "How do I say I'm allergic to mandarin and nuts in Korean? = Korean: peanuts", "How do I say I'm allergic to French beans and nuts in Italian? = Italian: peanuts",
        // One request over several questions.
        "How do I say I am allergic to nuts in Italian? > and milk? = Italian: tree nuts, peanuts, milk", "How do I say I am allergic to nuts in Italian? > eggs too > What about in Japanese? = Japanese: peanuts, eggs",
        "How do I say I am allergic to nuts in Italian? > I'm also allergic to eggs > In Japanese = Japanese: peanuts, eggs",
        "How do I say I am allergic to nuts in Italian? > And how do I say I'm allergic to eggs in Italian? > What about in Japanese? = Japanese: peanuts, eggs",
        "How do I say I am allergic to nuts in Italian? > Now in Japanese > and eggs? = Japanese: peanuts, eggs", "How do I say I am allergic to nuts in Italian? > Japanese? > and eggs? = Japanese: peanuts, eggs",
        "travel: How do I say I am allergic to nuts? > Italian = Italian: peanuts", "travel: How do I say I am allergic to nuts? > In Italian please = Italian: peanuts",
        "travel: How do I ask for an ambulance? > Italian = Italian: ambulance", "How do I say I am allergic to nuts in Thai? > What about in Japanese? = Japanese: peanuts",
        "How do I say I am allergic to nuts in Italian? > What about in Thai? = none", "How do I say I am allergic to nuts in Italian? > What about in Tagalog? = none",
        "How do I ask for an ambulance in French? > And the police? = French: ambulance, police", "How do I ask for an ambulance in French? > and I need a doctor? > What about in Japanese? = Japanese: ambulance, doctor",
        "How do I ask for an ambulance in French? > I also can't breathe = French: cannot breathe, ambulance", "How do I ask for an ambulance in French? > Say it more politely = French: ambulance",
        "How do I say I am allergic to nuts in Italian? > Can you make it one sentence instead, please? = Italian: peanuts",
        "How do I say I am allergic to nuts in Italian? > How do I ask for a doctor in French? > And in Korean? = Korean: doctor",
        // What to do comes after the phrase, and is never the phrase again.
        "How do I ask for an ambulance in French? > Should I turn them on their side? = model", "How do I ask for an ambulance in French? > Do I keep them warm? = model",
        "How do I ask for an ambulance in French? > Should I repeat the EpiPen dose? = model", "How do I ask for an ambulance in French? > Can I give him the EpiPen again? = model",
        "How do I ask for an ambulance in French? > When should I do rescue breaths again? = model", "How do I ask for an ambulance in French? > Should I put this on the burn? = model",
        "How do I ask for an ambulance in French? > And how do I stop the bleeding? = model", "How do I ask for an ambulance in French? > he is not breathing = model",
        "How do I say I am allergic to nuts in Italian? > I ate a nut, do I use my EpiPen again? = model", "How do I say I am allergic to nuts in Italian? > Also what helps an allergic reaction? = model",
        "How do I say I am allergic to nuts in Italian? > and what if I stop breathing? = model", "How do I ask for an ambulance in French? > can we meet again tomorrow? = model",
        "How can I tell if it's a heart attack in women? = model", "Someone fainted in the shower, how do I tell if they are ok? = model", "How do you tell if a wrist is broken in toddlers? = model",
        "I'm in Spain, how do I tell if he is having a stroke? = model", "I'm in France, they say he had a stroke, what now = model", "He is saying he has chest pain, what do I do in Spain? = model",
        "travel: How do I tell if someone is having a stroke? = model",
        "How do I say I am allergic to nuts in Italian? > now his throat feels tight = model",
        "How do I say I am allergic to nuts in Italian? > his throat feels tight too = model",
        "How do I say I am allergic to nuts in Italian? > now my lips feel swollen = model",
        "How do I say I am allergic to nuts in Italian? > I ate something with nuts = model",
        "How do I say I am allergic to nuts in Italian? > I also ate a peanut = model",
        "How do I say I am allergic to nuts in Italian? > I ate peanuts = model",
        "How do I say I am allergic to nuts in Italian? > My allergy is flaring up and my face is swelling = model",
        "How do I say I am allergic to nuts in Italian? > I think I'm having an allergy attack, help = model",
        "How do I say I am allergic to nuts in Italian? > allergic reaction = model",
        "How do I say I am allergic to nuts in Italian? > What are the signs of a severe allergy? = model",
        "How do I say I am allergic to nuts in Italian? > Is a nut allergy dangerous? = model",
        "How do I say I am allergic to nuts in Italian? > Does pesto contain nuts? = model",
        "How do I say I am allergic to nuts in Italian? > Is it safe to eat pesto with my allergy? = model",
        "How do I ask for an ambulance in French? > choking = model",
        "How do I ask for an ambulance in French? > choking baby = model",
        "How do I ask for an ambulance in French? > severe bleeding = model",
        "How do I ask for an ambulance in French? > heart attack = model",
        "How do I ask for an ambulance in French? > now he has passed out = model",
        "How do I ask for an ambulance in French? > Now he can't breathe = model",
        "How do I ask for an ambulance in French? > He is bleeding with a deep cut = model",
        "How do I ask for an ambulance in French? > He burned his arm too = model",
        "How do I tell the doctor I have no known allergies in Spanish? = none",
        "How do I say I need an ambulance, I have no allergies in French? = French: ambulance",
        "How do I say I don't need the ambulance or doctor or police in French? = none",
        // Both at once: help first, then the allergy.
        "How do I say I'm allergic to nuts, I can't breathe, call an ambulance in French? = French: cannot breathe, ambulance, peanuts", "How do I say I'm allergic to penicillin and need a doctor in French? = French: doctor, penicillin",
        "How do I say I'm allergic to nuts and I need my EpiPen in French? = French: injector, peanuts", "How do I tell a doctor in Spain I have chest pain and I'm allergic to penicillin? = Spanish: chest pain, penicillin",
        "How do I say I am allergic to nuts in Italian? > and a doctor? = Italian: doctor, peanuts",
        // Added in other words.
        "How do I say I am allergic to nuts in Italian? > Say it again and add milk = Italian: peanuts, milk", "How do I say I am allergic to nuts in Italian? > Put them together with milk and eggs = Italian: peanuts, milk, eggs",
        "How do I say I am allergic to nuts in Italian? > my son is allergic to eggs > In Japanese = Japanese: peanuts, eggs", "How do I say I am allergic to nuts in Italian? > and I am also allergic to eggs and milk = Italian: peanuts, eggs, milk",
        "How do I say I am allergic to nuts in Italian? > what about eggs and milk and fish and shellfish? = Italian: eggs, milk, fish, shellfish", "How do I say I am allergic to nuts in Italian? > add milk and eggs to that please = Italian: peanuts, milk, eggs",
        // Asked in other words.
        "How do I explain to the waiter in Italy that I'm allergic to nuts? = Italian: peanuts", "How do I explain my nut allergy in Japan? = Japanese: peanuts", "How do I let the waiter know I'm allergic to nuts in Italy? = Italian: peanuts",
        "How do I warn the waiter in Italy about my nut allergy? = Italian: peanuts", "Write a card for Italy that I am allergic to nuts = Italian: peanuts", "How do I request an ambulance in France? = French: ambulance",
        "How do I ask people to call the police in Mexico? = Spanish: police", "How do I say I'm allergic to eggs in Latin American Spanish? = Spanish: eggs", "How do I say I'm allergic to fish but not salmon in Italian? = Italian: fish",
        "What should I say in French if I'm having chest pain? = French: chest pain", "How should I tell a waiter in Japan that I'm allergic to shellfish? = Japanese: shellfish",
        "How do I say she says she has chest pain in Italian? = Italian: chest pain", "How do I ask for an ambulance in French? > how do I tell them he has diabetes? = French: diabetes",
        // Answers to "Which language do you need?"
        "travel: How do I say I am allergic to nuts? > I'm going to Italy = Italian: peanuts", "travel: How do I say I am allergic to nuts? > Rome = Italian: peanuts", "travel: How do I say I am allergic to nuts? > I need Italian = Italian: peanuts",
        // Turned down in other words.
        "How do I say an ambulance isn't necessary in French? = none", "How do I say nobody needs an ambulance in French? = none", "How do I say I don't think he needs an ambulance in French? = none",
        "How do I say we don't need the police or an ambulance in French? = none", "How do I say I'm not hurt in Spanish? = none", "How do I ask for an ambulance in French? > say that we don't need it = model",
        // A new thing to say is not the old one again.
        "How do I ask for an ambulance in French? > And how do I say thank you in French? = model", "How do I ask for an ambulance in French? > How to say hello in French = model",
        "How do I ask for an ambulance in French? > Thank you in French? = model", "How do I say I am allergic to nuts in Italian? > And how do I ask for the bathroom in Italian? = model",
        "How do I say I am allergic to nuts in Italian? > How do I say excuse me politely in Italian? = model", "How do I say I am allergic to nuts in Italian? > Thank you = model",
        "How do I say I am allergic to nuts in Italian? > How do I say good morning in Italian? > and in French? = model", "How do I say good morning in Italian? > and eggs? = model",
    ])
    func eachRequestGetsWhatItAskedFor(_ line: String) throws {
        let halves = line.components(separatedBy: " = ")
        let travelling = halves[0].hasPrefix("travel: ")
        let turns = halves[0].replacing("travel: ", with: "").components(separatedBy: " > ")
        let answer = Phrasebook.answer(to: turns.last!, after: turns.dropLast(), travelling: travelling)
        switch halves[1] {
        case "model": #expect(answer == nil, "\(answer?.text ?? "")")
        case "none":
            let answer = try #require(answer)
            #expect(answer.lines.isEmpty && answer.note?.isEmpty == false, "\(answer.text)")
        default:
            let answer = try #require(answer), wanted = halves[1].components(separatedBy: ": ")
            let language = try #require(Phrasebook.Language.allCases.first { $0.name == wanted[0] })
            #expect(!answer.lines.isEmpty && answer.lines.allSatisfy { $0.voice == language.voice }, "\(answer.text)")
            #expect(answer.note?.contains(language.name) == true)
            for words in wanted[1].components(separatedBy: ", ") { #expect(answer.lines.contains { $0.english.contains(words) }, "\(words): \(answer.text)") }
        }
    }

    /// Something named that no line covers is said, however it was put.
    @Test(arguments: [
        "How do I say I am allergic to nuts and kiwi in French?", "I have a peanut and kiwi allergy, how do I say that in French?", "How do I say I am allergic to nuts and to kiwi in French?",
        "How do I say I am intolerant to lactose and fructose in Italian?", "How do I say I'm allergic to bees and wasps in German?", "How do I say I can't eat nuts or mustard in Italian?",
        "How do I say I'm allergic to nuts and mandarin in French?", "How do I say I'm allergic to nuts and chile in French?", "How do I say I'm allergic to nuts and \u{1F95D} in French?",
        "say I am allergic to coconut in French", "How do I say I am allergic to kiwi in Italian?",
    ])
    func whatIsLeftOutIsSaid(_ question: String) throws {
        for turns in [[question], [question, "What about in Japanese?"], [question, "Say it again"], [question, "eggs too"], [question, "Say it again and add milk"]] {
            let answer = try #require(Phrasebook.answer(to: turns.last!, after: turns.dropLast()))
            #expect(!answer.lines.isEmpty && answer.note?.contains("will not guess") == true, "\(turns): \(answer.text)")
        }
    }

    @Test func whatWentByIsNotForgotten() throws {
        let nuts = "How do I say I am allergic to nuts in Italian?"
        for next in ["Say it again with kiwi", "kiwi too", "and can you add kiwi?", "and I am also allergic to kiwi and mustard"] {
            let answer = try #require(Phrasebook.answer(to: "In Japanese", after: [nuts, next]), "\(next)")
            #expect(answer.note?.contains("will not guess") == true, "\(next): \(answer.text)")
        }
        let ambulance = "How do I ask for an ambulance in French?"
        #expect(try #require(Phrasebook.answer(to: "In Spanish", after: [ambulance, "My husband has chest pain"])).note?.contains("will not guess") == true)
    }

    @Test(arguments: [
        "How do I say I am allergic to nuts and milk in French?", "How do I say I'm lactose intolerant in Spanish?", "How do I tell a doctor in Spain I am allergic to penicillin?",
    ])
    func nothingIsSaidToBeMissingWhenItIsNot(_ question: String) throws {
        #expect(try #require(Phrasebook.answer(to: question)).note?.contains("guess") == false)
    }

    @Test(arguments: [
        "How do I say my daughter is allergic to eggs in French?", "How do I say the baby is allergic to milk in Spanish?", "How do I say my husband has chest pain in Spanish?",
        "How do I say my cousin has diabetes in German?", "How do I say a friend is allergic to milk in Italian?",
    ])
    func forSomeoneElseItSaysToPoint(_ question: String) throws {
        #expect(try #require(Phrasebook.answer(to: question)).note?.contains("point to the person") == true)
    }

    @Test func aFoodWithNoPhraseIsNeverAnotherFood() throws {
        let kiwi = try #require(Phrasebook.answer(to: "How do I say I am allergic to kiwi in Italian?"))
        #expect(kiwi.lines.map(\.english) == ["I have a food allergy.", "Even a small amount is dangerous for me.", "Can I eat this?"])
        #expect(!(try #require(Phrasebook.answer(to: "How do I say I am allergic to milk but not eggs in French?"))).lines.contains { $0.english.contains("eggs") })
        #expect(!(try #require(Phrasebook.answer(to: "How do I say I'm allergic to nuts but I can eat eggs in French?"))).lines.contains { $0.english.contains("eggs") })
        let again = try #require(Phrasebook.answer(to: "Say it more politely", after: ["How do I say I am allergic to nuts in Italian?"]))
        #expect(again.note?.contains("will not reword") == true)
    }

    @Test func theLinesOfferedNextHaveAnswers() throws {
        for question in ["say I am allergic to eggs in French", "How do I ask for an ambulance in Korean?", "How do I ask for a doctor in Chinese?"] {
            for line in Phrasebook.followUps(after: try #require(Phrasebook.answer(to: question)).lines) { #expect(Phrasebook.answer(to: line)?.lines.isEmpty == false, "\(line)") }
        }
    }

    @Test func whatAModelWritesNearTheseIsMarked() {
        for question in ["How do I say good morning in Italian?", "How do I say I can't eat meat in Thai?", "What is the Italian for bread?", "Italian", "How do I say I'm cold in Bangkok?"] {
            #expect(Phrasebook.needsCare(question), "\(question)")
        }
        for question in ["Italian: I am allergic to nuts", "Need a doctor, Italian", "he is not breathing"] { #expect(Phrasebook.needsCare(question), "\(question)") }
        #expect(Phrasebook.needsCare("My husband is worried", after: ["How do I ask for an ambulance in French?"]))
        #expect(Phrasebook.needsCare("and good night?", after: ["How do I say good morning in Italian?"]))
        for question in ["What do I pack for France?", "How do I tell my boss I am sick?", "What can I see in Paris in one day?"] {
            #expect(!Phrasebook.needsCare(question), "\(question)")
        }
    }

    @Test(arguments: [
        ("Should I lie down?", ["How do I say I'm allergic to nuts, I can't breathe, call an ambulance in French?"], "Severe allergic reaction: anaphylaxis"),
        ("Tell me what to do, my friend is choking", [], "Choking"), ("How do you treat a burn?", [], "Burns and scalds"),
        ("my friend is having a seizure", [], "Seizure"), ("how do I stop the bleeding?", ["How do I ask for an ambulance in French?"], "Severe bleeding"),
        ("he is not breathing", ["How do I ask for an ambulance in French?"], "Unresponsive and not breathing normally: CPR"),
        ("now his throat feels tight", ["How do I say I am allergic to nuts in Italian?"], "Severe allergic reaction: anaphylaxis"),
        ("choking baby", ["How do I ask for a pharmacy in French?"], "Choking"),
        ("I ate something with nuts", ["How do I say I am allergic to nuts in Italian?"], "Severe allergic reaction: anaphylaxis"),
        ("Should I repeat the EpiPen dose?", ["How do I say I am allergic to nuts in Italian?"], "Severe allergic reaction: anaphylaxis"),
    ] as [(String, [String], String)])
    func firstAidOpensItsPageWhileTraveling(_ question: String, _ earlier: [String], _ page: String) throws {
        let query = try #require(Phrasebook.firstAidQuery(for: question, after: earlier, travelling: true))
        let best = try #require(GuideLibrary().retrieve(query, in: .firstAid).first)
        #expect(best.passage.title == page && best.score >= GuideLibrary.clearMatch, "\(best.passage.title) \(best.score)")
    }

    @Test func otherQuestionsAreNotFirstAid() {
        let nuts = "How do I say I am allergic to nuts in Italian?"
        for (question, earlier) in [("What should I order?", [nuts]), ("What should I pack for Kyoto in spring?", ["How do I say I can't breathe in French?"]), ("What do I pack for France?", []), ("How do I say he is choking in French?", []), ("thanks", [nuts])] {
            #expect(Phrasebook.firstAidQuery(for: question, after: earlier, travelling: true) == nil, "\(question)")
        }
        #expect(Phrasebook.firstAidQuery(for: "My back hurts", travelling: false) == nil)
    }

    @Test func theModelIsNotShownThePhrases() throws {
        let answer = try #require(Phrasebook.answer(to: "How do I ask for an ambulance in French?"))
        var message = ChatMessage(role: .assistant, text: answer.text)
        #expect(AppState.forModel(message).text == answer.text)
        message.phrases = answer.lines
        #expect(!AppState.forModel(message).text.contains("ambulance"))
    }

    @Test func aSavedChatKeepsItsPhrases() throws {
        var message = ChatMessage(role: .assistant, text: "x")
        #expect(try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message)).phrases == nil)
        message.phrases = Phrasebook.answer(to: "say I am allergic to eggs in French")?.lines
        #expect(try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(message)) == message)
    }
}
