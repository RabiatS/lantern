import Foundation

/// A line to say or show to someone, with what it means.
nonisolated struct PhraseLine: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let words: String
    let english: String
    /// Such as "it-IT", for the voice that says it.
    let voice: String

    init(words: String, english: String, voice: String) {
        self.id = UUID()
        self.words = words
        self.english = english
        self.voice = voice
    }
}

/// Allergy and emergency phrases written into the app.
///
/// Asked for "I am allergic to nuts" in Italian, the 1B model gave the word for
/// fruit. Nobody can check a language they do not speak, so these questions
/// never reach a model: the answer is one of these lines, or a plain statement
/// that there is not one.
nonisolated enum Phrasebook {
    struct Answer: Equatable, Sendable {
        /// Shown above the lines, or alone when there are none.
        var note: String?
        var lines: [PhraseLine]
        var language: Language?

        /// The whole answer in plain words, for copying, sharing and the chat's history.
        var text: String {
            ([note].compactMap(\.self) + lines.map { "**\($0.words)**\n\($0.english)" }).joined(separator: "\n\n")
        }
    }

    enum Language: String, CaseIterable, Sendable {
        case spanish = "es", french = "fr", italian = "it", german = "de", portuguese = "pt"
        case japanese = "ja", chinese = "zh", korean = "ko"

        var name: String {
            switch self {
            case .spanish: "Spanish"
            case .french: "French"
            case .italian: "Italian"
            case .german: "German"
            case .portuguese: "Portuguese"
            case .japanese: "Japanese"
            case .chinese: "Chinese"
            case .korean: "Korean"
            }
        }

        var voice: String {
            switch self {
            case .spanish: "es-MX"
            case .french: "fr-FR"
            case .italian: "it-IT"
            case .german: "de-DE"
            case .portuguese: "pt-BR"
            case .japanese: "ja-JP"
            case .chinese: "zh-CN"
            case .korean: "ko-KR"
            }
        }

        /// Its name, and countries where it is what most people speak.
        fileprivate var places: String {
            switch self {
            case .spanish: "spanish|spain|mexico|argentina|colombia|chile|peru|costa rica|guatemala|cuba|ecuador"
            case .french: "french|france"
            case .italian: "italian|italy"
            case .german: "german|germany|austria"
            case .portuguese: "portuguese|portugal|brazil"
            case .japanese: "japanese|japan"
            case .chinese: "chinese|mandarin|china"
            case .korean: "korean|korea|south korea"
            }
        }
    }

    struct Table: Decodable, Sendable {
        let allergies: [String: [String: String]]
        let emergencies: [String: [String: String]]
    }

    static let table: Table? = {
        guard let url = Bundle.main.url(forResource: "phrases", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Table.self, from: data)
    }()

    /// What each phrase is asked for by. Order is the order they are shown in.
    static let allergens: [(key: String, words: String)] = [
        ("treeNuts", "nuts?|tree ?nuts?|walnuts?|almonds?|hazelnuts?|cashews?|pistachios?|pecans?|macadamias?|pine nuts?"),
        ("peanuts", "(?<!tree )(?<!brazil )(?<!pine )(?<!macadamia )nuts?|peanuts?|groundnuts?"),
        ("milk", "milk|dairy|lactose|cheese|butter|cream"),
        ("eggs", "eggs?"),
        ("fish", "fish|salmon|tuna|cod|seafood"),
        ("shellfish", "shellfish|shrimps?|prawns?|crabs?|lobsters?|mussels?|clams?|oysters?|scallops?|squid|octopus|calamari|seafood"),
        ("wheat", "wheat|gluten|c(o)?eliac"),
        ("sesame", "sesame|tahini"),
        ("soy", "soy|soya|soybeans?|tofu"),
        ("penicillin", "penicillin|amoxicillin"),
        ("beeStings", "bees?|bee stings?|wasps?|wasp stings?"),
    ]

    static let emergencies: [(key: String, words: String)] = [
        ("breathing", "(cannot|can not|cant|can't|trouble|hard to) breath(e|ing)"),
        ("injector", "epi ?pen|epinephrine|adrenaline|auto ?injector"),
        ("chestPain", "chest (pain|hurts)|heart attack"),
        ("diabetes", "diabet(es|ic)"),
        ("ambulance", "ambulance"),
        ("doctor", "doctor|medic"),
        ("hospital", "hospital|emergency room"),
        ("pharmacy", "pharmacy|pharmacist|drugstore|chemist"),
        ("police", "police"),
        ("help", "(ask|call|shout|yell|cry) for help|say help|i need help|help me,? please"),
    ]

    /// The lines for a question, or nil when it is not asking for one of these.
    ///
    /// `earlier` are the person's questions so far. "And peanuts?" says neither
    /// the language nor that it is about an allergy; the one before it did.
    static func answer(to question: String, after earlier: [String] = [], travelling: Bool = false, table: Table? = table) -> Answer? {
        guard let table else { return nil }
        // The milk in almond milk is not milk, and the Brazil in Brazil nuts is
        // not a place to speak Portuguese.
        let asked = plain(question).replacing(/\b(peanut|almond|cashew|soy|coconut|oat|rice) (butter|milk)\b/) { "\($0.1)" }
        let isShort = asked.split(separator: " ").count <= 6
        let before = isShort ? earlier.last(where: { wantsPhrase(plain($0)) && language(in: plain($0)) != nil }).map(plain) : nil

        guard wantsPhrase(asked) || before != nil else { return nil }
        let other = otherLanguage(in: asked)
        let found = other == nil ? language(in: asked) ?? before.flatMap { language(in: $0) } : nil

        let mentionsAllergy = has(asked, "allerg(y|ies|ic)|intoleran(t|ce)|c(o)?eliac")
        let earlierAllergy = before.map { has($0, "allerg(y|ies|ic)|intoleran(t|ce)|c(o)?eliac") } ?? false
        if has(asked, "(not|isnt|isn't|no longer) allergic|no allerg(y|ies)") { return nil }

        var foods = allergens.filter { has(asked, $0.words) }.map(\.key)
        // "What about in Japanese?" means the same foods.
        if foods.isEmpty, earlierAllergy, !mentionsAllergy, language(in: asked) != nil, !emergencies.contains(where: { has(asked, $0.words) }), let before {
            foods = allergens.filter { has(before, $0.words) }.map(\.key)
            return language(in: asked).flatMap { allergy(foods, in: $0, table: table) }
        }
        if foods.isEmpty, earlierAllergy, !mentionsAllergy, let found, let before {
            // Reworded by a small model, a right phrase becomes a wrong one.
            if has(asked, "say (it|that|this)|polite(ly)?|shorter|simpler|again|repeat|pronounce|pronunciation|reword") {
                var same = allergy(allergens.filter { has(before, $0.words) }.map(\.key), in: found, table: table)
                same?.note = "Lantern will not reword an allergy phrase, because a small change could make it wrong. Tap the speaker to hear one."
                return same
            }
            // "And kiwi?"
            if has(asked, "^(and|or|also|plus|what about|how about)"), !emergencies.contains(where: { has(asked, $0.words) }) {
                return allergy([], in: found, table: table)
            }
        }
        if mentionsAllergy || (earlierAllergy && !foods.isEmpty) {
            guard let found else {
                // Elsewhere, "how do I tell my boss about my allergy" is a
                // question for the model.
                guard other != nil || (travelling && !has(asked, "reactions?|hives|swelling|swollen")) else { return nil }
                return missing(other)
            }
            return allergy(foods, in: found, table: table, unknown: unknown(in: asked), forSomeoneElse: isSomeoneElse(asked))
        }

        // "How do I say my sister is a doctor in French?" needs a different line.
        guard let found, asked.split(separator: " ").count <= 18, let topic = emergencies.first(where: { has(asked, $0.words) }) else { return nil }
        let isPlace = ["ambulance", "doctor", "hospital", "pharmacy", "police"].contains(topic.key)
        let asksToSay = has(asked, "say|ask|tell|translate|translation|phrases?|words? for|how do you")
        guard before != nil || (asksToSay && (!isPlace || has(asked, "need|ask|call|where|find|nearest|get|words? for|want"))) else { return nil }
        guard let line = line(table.emergencies[topic.key], in: found) else { return nil }
        return Answer(note: nil, lines: [line], language: found)
    }

    private static func allergy(_ foods: [String], in language: Language, table: Table, unknown: Bool = false, forSomeoneElse: Bool = false) -> Answer? {
        func lines(_ keys: [String]) -> [PhraseLine] { keys.compactMap { line(table.allergies[$0], in: language) } }
        let person = forSomeoneElse ? " These say \u{201C}I\u{201D}, so point to the person with the allergy." : ""
        if foods.isEmpty {
            return Answer(note: "Lantern has no built-in phrase that names it, and will not guess. For a food, show its photo or written name with these. For anything else, show its name to a pharmacist." + person,
                          lines: lines(["anyFood", "smallAmount", "canIEat"]), language: language)
        }
        let isFood = foods.contains { !["penicillin", "beeStings"].contains($0) }
        let gap = unknown ? "Not everything you named is here. Lantern will not guess the rest: show a photo or the written name of it too." : ""
        let note = (gap + person).trimmingCharacters(in: .whitespaces)
        return Answer(note: note.isEmpty ? nil : note, lines: lines(foods + (isFood ? ["smallAmount", "canIEat"] : [])), language: language)
    }

    private static func missing(_ language: String?) -> Answer {
        let names = Language.allCases.map(\.name)
        let list = names.dropLast().joined(separator: ", ") + " and " + names.last!
        let first = language.map { "There is no built-in allergy phrase for \($0)." } ?? "Which language do you need?"
        return Answer(note: "\(first) Lantern has them for \(list). For any other, it will not guess, because a wrong word could hurt you. Show a photo of the food and ask someone who speaks the language.",
                      lines: [], language: nil)
    }

    /// Lines to tap next, in the same language.
    static func followUps(after lines: [PhraseLine]) -> [String] {
        guard let first = lines.first, let language = Language.allCases.first(where: { $0.voice == first.voice }) else { return [] }
        let isDoctor = lines.contains { $0.english.contains("doctor") }
        let isAmbulance = lines.contains { $0.english.contains("ambulance") }
        return [
            isAmbulance ? nil : "How do I ask for an ambulance in \(language.name)?",
            isDoctor ? nil : "How do I ask for a doctor in \(language.name)?",
            isDoctor || isAmbulance ? "How do I ask for a pharmacy in \(language.name)?" : nil,
        ].compactMap(\.self)
    }

    // MARK: Matching

    private static func line(_ entry: [String: String]?, in language: Language) -> PhraseLine? {
        guard let entry, let words = entry[language.rawValue], let english = entry["english"] else { return nil }
        return PhraseLine(words: words, english: english, voice: language.voice)
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").folding(options: .diacriticInsensitive, locale: nil)
    }

    private static func has(_ text: String, _ words: String) -> Bool {
        text.range(of: "\\b(\(words))\\b", options: .regularExpression) != nil
    }

    /// Something named after "allergic to" that no line covers: the kiwi in
    /// "nuts and kiwi". Leaving it out quietly would be worse than not answering.
    private static func unknown(in text: String) -> Bool {
        guard let start = text.range(of: "allerg(y|ic) to ", options: .regularExpression) else { return false }
        var rest = String(text[start.upperBound...])
        if let end = rest.range(of: "\\b(in|into|to|when|while|at|how|so|please|because|for)\\b|[.?!\"\u{201D}]", options: .regularExpression) { rest = String(rest[..<end.lowerBound]) }
        for (_, words) in allergens { rest = rest.replacingOccurrences(of: "\\b(\(words))\\b", with: " ", options: .regularExpression) }
        rest = rest.replacingOccurrences(of: "\\b(and|or|also|both|all|any|the|a|my|some|tree|brazil|pine|stings?|products?|kinds?|types?|of|most|other|raw|severely|very|as well|too)\\b", with: " ", options: .regularExpression)
        return rest.contains(where: \.isLetter)
    }

    private static func isSomeoneElse(_ text: String) -> Bool {
        has(text, "(my|our) (son|daughter|child|children|kids?|baby|toddler|wife|husband|partner|girlfriend|boyfriend|friend|mom|mum|mother|dad|father|sister|brother|grandma|grandpa|niece|nephew)|he|she|he's|she's")
    }

    /// Someone after words to say, not facts about hospitals in Japan.
    private static func wantsPhrase(_ text: String) -> Bool {
        has(text, "say|tell|ask|translate|translation|phrases?|words? for|how do you|write|explain|in (\(Language.allCases.map { $0.name.lowercased() }.joined(separator: "|"))|mandarin)")
            || otherLanguage(in: text) != nil
    }

    private static func language(in text: String) -> Language? {
        let text = text.replacingOccurrences(of: "brazil nut", with: "nut")
        // The language asked for beats a country that is only mentioned.
        return Language.allCases.first { has(text, "(in|into|to) (\($0.name.lowercased())\($0 == .chinese ? "|mandarin" : ""))") }
            ?? Language.allCases.first { has(text, $0.places) }
    }

    /// "in Thai": a language there are no lines for.
    private static func otherLanguage(in text: String) -> String? {
        others.first { has(text, "(in|into|to) \($0.lowercased())") }
    }

    private static let others: [String] = {
        let english = Locale(identifier: "en")
        let own = Set(Language.allCases.map(\.name) + ["English"])
        return Set(Locale.LanguageCode.isoLanguageCodes.compactMap { english.localizedString(forLanguageCode: $0.identifier) })
            .filter { name in name.count > 2 && name.allSatisfy(\.isLetter) && !own.contains(name) }
            .sorted()
    }()
}
