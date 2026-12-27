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
            case .spanish: "spanish|spain|mexico|argentina|colombia|chile|peru|costa rica|guatemala|cuba|ecuador|madrid|barcelona|seville|cancun|bogota|buenos aires|havana"
            case .french: "french|france|paris|lyon|marseille"
            case .italian: "italian|italy|rome|milan|venice|naples"
            case .german: "german|germany|austria|berlin|munich|hamburg|frankfurt"
            case .portuguese: "portuguese|portugal|brazil|lisbon|sao paulo|rio de janeiro"
            case .japanese: "japanese|japan|tokyo|osaka|kyoto"
            case .chinese: "chinese|mandarin|china|beijing|shanghai"
            case .korean: "korean|korea|south korea|seoul|busan"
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
        ("beeStings", "bees?|bee stings?"),
    ]

    static let emergencies: [(key: String, words: String)] = [
        ("breathing", "(cannot|can not|cant|can't|trouble|hard to|difficulty|struggling to) (breathe|breathing)|short of breath"),
        ("injector", "epi ?pen|epinephrine|adrenaline|auto ?injector"),
        ("chestPain", "chest (pain|hurts)|heart attack"),
        ("diabetes", "diabet(es|ic)"),
        ("ambulance", "ambulance"),
        ("doctor", "doctor|medic"),
        ("hospital", "hospital|emergency room"),
        ("pharmacy", "pharmacy|pharmacist|drugstore|chemist"),
        ("police", "police"),
        ("help", "(ask|asking|call|shout|yell|cry) for help|say help|i need help|help me"),
    ]

    /// Trouble there is no line for. These get the lines that call for help.
    private static let trouble = "(not|isn't|isnt|stopped|no longer) (breathing|responding|waking up)|unresponsive|no pulse|heart attack|strokes?|seizures?|convulsions?|unconscious|collapsed|passed out|faint(ed|ing)|bleeding|chok(es|ed|ing)|poison(ed|ing)|overdos(e|ed|ing)|drown(ed|ing)|miscarriage|asthma attack|inhaler|insulin|burn(ed|t)|(broke|broken) (my |his |her |an? )?(arm|leg|bone|wrist|ankle|ribs?|hip|foot|hand|neck|back)|(arm|leg|bone|wrist|ankle|hip|foot|hand|neck) is broken|hurts?|(in|have|having|has|much|bad|severe) pain|badly injured|on fire|there is a fire|there's a fire|allergic reaction|allergic shock|anaphyla(xis|ctic)|(an|medical) emergency"

    /// What someone is asking to have said, put together from their questions:
    /// "allergic to nuts, in Italian", "and eggs?", "what about in Japanese?"
    private struct Ask {
        var parts: [String]
        var language: Wanted
        /// Something about an allergy or an emergency went by without being
        /// taken in, so the next answer has to say it may be incomplete.
        var missed = false

        var isAllergy: Bool { parts.contains(where: Phrasebook.isAllergy) }
    }

    private enum Wanted: Equatable {
        case unsaid
        case language(Language)
        /// One there are no lines for, with its name when it was given.
        case none(String?)
    }

    /// The lines for a question, or nil when it is not asking for one of these.
    ///
    /// A request about an allergy or an emergency that no line fits still gets
    /// an answer: a plain statement that there is not one. Everything else, what
    /// to do about an allergic reaction included, is for the guides and the model.
    ///
    /// `earlier` are the person's questions so far. "And peanuts?" says neither
    /// the language nor that it is about an allergy; the ones before it did.
    static func answer(to question: String, after earlier: [String] = [], travelling: Bool = false, table: Table? = table) -> Answer? {
        guard let table else { return nil }
        let asked = plain(question)
        let before = earlier.map(plain).reduce(nil) { step($0, $1).ask }
        let now = step(before, asked)
        guard now.isAnswer, let ask = now.ask else { return nil }
        switch ask.language {
        case .language(let language):
            var answer = answer(ask, in: language, table: table)
            if isRewording(asked), !answer.lines.isEmpty {
                answer.note = "Lantern will not reword these, because a small change could make them wrong. " + (answer.note ?? "")
            }
            return answer
        case .none(let name): return missing(name, isAllergy: ask.isAllergy)
        // Elsewhere, "how do I tell my boss about my allergy" is for the model.
        case .unsaid: return travelling ? missing(nil, isAllergy: ask.isAllergy) : nil
        }
    }

    /// Whether a reply a model writes needs to say so: a translation, or anything
    /// near an allergy or an emergency, where it could pass for a built-in phrase.
    static func needsCare(_ question: String, after earlier: [String] = []) -> Bool {
        let asked = plain(question)
        if wanted(in: asked) != .unsaid, asksForWords(asked) || isOnlyALanguage(asked) { return true }
        if isAllergy(asked) || has(asked, trouble) || !needs(in: asked).isEmpty { return true }
        if earlier.map(plain).reduce(nil, { step($0, $1).ask }) != nil { return true }
        let goesOn = isRewording(asked) || (asked.split(separator: " ").count <= 6 && has(asked, joining))
        return goesOn && (earlier.last.map { needsCare($0, after: earlier.dropLast()) } ?? false)
    }

    /// What to look up in the first aid guide, for someone who is traveling or
    /// has just asked for one of these phrases, and now needs to know what to do.
    static func firstAidQuery(for question: String, after earlier: [String] = [], travelling: Bool) -> String? {
        let asked = plain(question)
        let ask = earlier.map(plain).reduce(nil) { step($0, $1).ask }
        guard travelling || ask != nil, asksWhatToDo(asked) || !asksForWords(asked) else { return nil }
        func isUrgent(_ text: String) -> Bool {
            has(text, trouble + "|burns?|wounds?|stung|heart attack") || !Set(needs(in: text)).isDisjoint(with: ["breathing", "chestPain", "diabetes", "injector"])
        }
        if isUrgent(asked) { return question }
        // "Now his throat feels tight", after asking about an allergy.
        if let ask, ask.isAllergy, has(asked, symptoms) { return "severe allergic reaction: " + question }
        // "Should I lie down?" says nothing on its own. What came before does.
        let bare = Set("should shall can could do i we you he she they him her them it their his my me what now next then else to for the a if or and in on up down back side lie lay sit stand move walk wait stay leave turn put keep hold raise eat drink sleep rest help more again still alone legs head water warm cold calm".split(separator: " ").map(String.init))
        guard let ask, asksWhatToDo(asked), tokens(asked).allSatisfy(bare.contains) else { return nil }
        let urgent = ask.parts.filter(isUrgent)
        return urgent.isEmpty ? nil : (urgent + [question]).joined(separator: " ")
    }

    private static let joining = "^(and|or|also|plus|now|what about|how about)"

    /// Take one more question into account, and say whether it is one to answer.
    private static func step(_ before: Ask?, _ asked: String) -> (ask: Ask?, isAnswer: Bool) {
        let count = asked.split(separator: " ").count
        let wanted = wanted(in: asked)
        let words = asksForWords(asked)
        let allergy = isAllergy(asked)
        let isHelp = !needs(in: asked).isEmpty || has(asked, trouble)
        let joins = has(asked, joining + "|also|too|as well|add|include|with")

        // "Should I turn them on their side?" is never a phrase to say.
        guard !asksWhatToDo(asked), count <= 40 else { return (before, false) }

        if words, allergy || isHelp {
            // "How do I tell them he has diabetes?" is still in French.
            var ask = Ask(parts: [asked], language: wanted == .unsaid ? before?.language ?? .unsaid : wanted)
            if let before, joins {
                ask = before
                ask.parts.append(asked)
                if wanted != .unsaid { ask.language = wanted }
            }
            return (ask, true)
        }
        guard var ask = before else { return (nil, false) }
        if isSameAgain(asked) || (count <= 8 && !allergy && !isHelp && !words && isLanguage(wanted) && !isLanguage(ask.language)) {
            if wanted != .unsaid { ask.language = wanted }
            return (ask, true)
        }
        // More of the same only when it plainly names something to add: "and
        // eggs?", "my son is allergic to milk", "and a doctor?". "Now his
        // throat feels tight" and "choking" need the guide, not the phrase again.
        let food = !foods(in: asked).isEmpty, places = !topics(in: asked).isEmpty
        let adds = has(asked, "^(and|or|also|plus|what about|how about)|also|too|as well|add|include")
        if !has(asked, trouble), !has(asked, symptoms), !asksAbout(asked) {
            let saysSo = has(asked, "(all?ergic|intolerant|all?erg(y|ies)) to|(cannot|can not|can't|cant|must not) (eat|have|drink)")
            let isKiwi = ask.isAllergy && adds && count <= 8 && !has(asked, "why|when|who|where|how (much|long)|can|is|are|thanks|thank|i|he|she|it|they|we|his|her|then")
            if saysSo || (adds && count <= 12 && (allergy || isHelp || places || (food && ask.isAllergy))) || (count <= 3 && (places || (food && ask.isAllergy)))
                || isKiwi || (isRewordingIt(asked) && (food || has(asked, "add|with|include|plus"))) {
                ask.parts.append(asked)
                if wanted != .unsaid { ask.language = wanted }
                return (ask, true)
            }
        }
        // Something else to say: what came before is over.
        if words || wanted != .unsaid { return (nil, false) }
        if isHelp || food || joins { ask.missed = true }
        return (ask, false)
    }

    /// What a reaction feels like, or that something was eaten.
    private static let symptoms = "ate|eaten|swallowed|feel|feels|feeling|felt|throat|lips?|tongue|face|mouth|swell|swells|swelling|swollen|tight|dizzy|rash|hives|itch|itchy|itching|vomit|vomiting|wheezing|(allergy|allergic) (attack|reaction)|flaring|signs?|symptoms?"

    /// A question about the allergy, such as "does pesto contain nuts?".
    private static func asksAbout(_ text: String) -> Bool {
        has(text, "^(is|are|does|did|do|which|why|will|would|could it|has|have)|what (are|is|does)|is it safe|safe to")
    }

    private static func isLanguage(_ wanted: Wanted) -> Bool {
        if case .language = wanted { true } else { false }
    }

    /// Every line for what was asked, help first, with whatever is not there
    /// said before them.
    private static func answer(_ ask: Ask, in language: Language, table: Table) -> Answer {
        let named = ask.parts.flatMap { part in needs(in: part).map { ($0, isRefused($0, in: part)) } }
        var help = emergencies.map(\.key).filter { key in named.contains { $0.0 == key && !$0.1 } }
        let isTrouble = ask.parts.contains(where: isInTrouble)
        let allergyParts = ask.parts.filter { !saysNoAllergy($0) }
        let isAllergy = allergyParts.contains(where: Self.isAllergy)
        let namedFoods = Set(allergyParts.flatMap { foods(in: $0) })

        // "I don't need an ambulance" must never become "call an ambulance".
        guard !help.isEmpty || isTrouble || isAllergy, !help.isEmpty || isTrouble || !(ask.parts.last.map { saysNoAllergy($0) } ?? false) else {
            return Answer(note: "Lantern has no built-in phrase for that, and will not guess. Its phrases say that you do need help, or do have the allergy.", lines: [], language: language)
        }
        var notes = ["\(language.name). Each phrase says only what the English under it says."]
        if isTrouble {
            notes.append("There is no built-in phrase for all of that, and Lantern will not guess. The first ones ask for help.")
            for key in ["ambulance", "doctor"] where !help.contains(key) { help.append(key) }
        } else if named.contains(where: \.1) || allergyParts.count < ask.parts.count {
            notes.append("There is no built-in phrase for the rest, and Lantern will not guess.")
        }
        var lines = help.compactMap { line(table.emergencies[$0], in: language) }
        if isAllergy {
            var keys = allergens.map(\.key).filter(namedFoods.contains)
            if keys.isEmpty {
                notes.append("Lantern has no built-in phrase that names the allergy, and will not guess. For a food, show its photo or written name with these. For anything else, show its name to a pharmacist.")
                keys = ["anyFood"]
            } else if ask.missed || ask.parts.contains(where: namesMore) {
                notes.append("Something you named may not be here. Lantern will not guess it: show a photo or its written name too.")
            }
            if !Set(keys).isSubset(of: ["penicillin", "beeStings"]) { keys += ["smallAmount", "canIEat"] }
            lines += keys.compactMap { line(table.allergies[$0], in: language) }
        } else if ask.missed || (!isTrouble && ask.parts.contains(where: namesMore)) {
            notes.append("Something you said may not be here, and Lantern will not guess it.")
        }
        if ask.parts.contains(where: isSomeoneElse), isAllergy || !Set(help).isDisjoint(with: ["breathing", "chestPain", "diabetes", "injector"]) {
            notes.append("Some say \u{201C}I\u{201D}, so point to the person they are about.")
        }
        return Answer(note: notes.joined(separator: " "), lines: lines, language: language)
    }

    private static func missing(_ language: String?, isAllergy: Bool) -> Answer {
        let names = Language.allCases.map(\.name)
        let list = names.dropLast().joined(separator: ", ") + " and " + names.last!
        let first = language.map { "There is no built-in \(isAllergy ? "allergy" : "emergency") phrase for \($0)." } ?? "Which language do you need?"
        let last = isAllergy ? "Show a photo of the food and ask someone who speaks the language." : "Point, show a photo, and ask anyone nearby who speaks English to call for help."
        return Answer(note: "\(first) Lantern has them for \(list). For any other, it will not guess, because a wrong word could hurt you. \(last)",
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

    /// Lowercase, no quotation marks or accents. The milk in almond milk is not
    /// milk, so it goes; the Brazil in Brazil nuts is not a place.
    private static func plain(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").folding(options: .diacriticInsensitive, locale: nil)
            .replacing(/["\u{201C}\u{201D}\u{AB}\u{BB}]/, with: " ")
            .replacing(/\b(peanut|almond|cashew|soy|coconut|oat|rice) (butter|milk)\b/) { "\($0.1)" }
            .replacing("brazil nut", with: "tree nut")
            .replacing(/\b(latin american|mexican|european|castilian|brazilian) (spanish|portuguese)\b/) { "\($0.2)" }
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func has(_ text: String, _ words: String) -> Bool {
        text.range(of: "\\b(\(words))\\b", options: .regularExpression) != nil
    }

    /// "Milk but not eggs" is milk.
    private static func foods(in text: String) -> [String] {
        let words = allergens.map(\.words).joined(separator: "|")
        let kept = text.replacingOccurrences(of: "\\bbut (?:i'm |i am |am )?not (?:allergic )?(?:to )?(?:\(words))\\b", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\b(?:i|he|she|we|they) can (?:still |also )?(?:eat|have|drink) (?:\\w+ )?(?:\(words))\\b", with: " ", options: .regularExpression)
        return allergens.filter { has(kept, $0.words) }.map(\.key)
    }

    private static func topics(in text: String) -> [String] {
        emergencies.filter { has(text, $0.words) }.map(\.key)
    }

    /// "I can't eat nuts" is asked by people with an allergy, so it gets the
    /// careful answer. "I can't eat meat" is not one of these.
    private static func isAllergy(_ text: String) -> Bool {
        let text = text.replacingOccurrences(of: "allergic (reaction|shock)", with: " ", options: .regularExpression)
        return has(text, "all?erg(y|ies|ic)|intoleran(t|ce|ces)|c(o)?eliac")
            || (has(text, "(cannot|can not|cant|can't|must not|mustn't|not allowed to|unable to) (eat|have|drink|touch)|must avoid|have to avoid|contains?|react(s)? (badly )?to|makes? me (sick|ill)|kill me") && !foods(in: text).isEmpty)
    }

    private static let negation = "(?:\\w+n't|dont|doesnt|didnt|isnt|wont|wasnt|cannot|not|no|never|without|cancel|cancelled|avoid|refuse|nobody|no one|none)"

    /// "I'm not allergic to milk", "I don't have a peanut allergy".
    private static func saysNoAllergy(_ text: String) -> Bool {
        has(text, "\(negation) (?:(?:have|really|actually|longer|known|drug|drugs|medicine|medication|medical|other|serious|severe|an?|any|to|be|food|\(allergens.map(\.words).joined(separator: "|"))) )*(?:all?erg(?:y|ies|ic)|intoleran(?:t|ce)|c(?:o)?eliac)")
    }

    private static let asking = "(?:really|actually|want|wanted|need|needs|needed|have|has|having|had|call|calling|called|to|an?|the|any|you|your|my|us|me|him|her|them|he|she|they|let|for|get|getting|send|sending|longer|see|think|i|we|is|are|be|been|being|going|ask|asking)"

    /// Whether every mention of a topic is turned down: "don't call the
    /// police". Only words that belong to asking may stand between, so "he is
    /// not responding, call an ambulance" still calls one.
    private static func isRefused(_ key: String, in text: String) -> Bool {
        guard let words = emergencies.first(where: { $0.key == key })?.words else { return false }
        let every = emergencies.map(\.words).joined(separator: "|")
        let refused = "\\b\(negation) (?:\(asking) )*(?:(?:\(every)) (?:or|nor) (?:\(asking) )*)*(?:\(words))\\b|\\b(?:\(words)) (?:is not|isn't|isnt|not) (?:needed|necessary|required)\\b"
        return !has(text.replacingOccurrences(of: refused, with: " ", options: .regularExpression), words)
    }

    /// Trouble with no line of its own, and not "I'm not hurt".
    private static func isInTrouble(_ text: String) -> Bool {
        let fine = "\\b\(negation) (?:\(asking) )*(?:hurts?|injured|heart attack|strokes?|seizures?|bleeding|choking|burn(?:ed|t)|faint(?:ed|ing))\\b|\\bchest (?:pain|hurts)\\b"
        return has(text.replacingOccurrences(of: fine, with: " ", options: .regularExpression), trouble)
    }

    /// What to do, whether something is so, or what someone said. Those are for
    /// the guides and the model, whatever else is in them.
    private static func asksWhatToDo(_ text: String) -> Bool {
        let telling = "(?:say|ask|tell|translate|explain|let|warn|show|request|shout|yell|call for|phrase|pronounce|write|put|get)"
        return has(text, "how (?:do|can|should|could|would) (?:i|you|we) (?!\(telling)\\b)\\w+|how to (?!\(telling)\\b)\\w+|(?:tell|know|see) (?:if|whether|when|the difference)|tell me (?:what|if|how to (?!\(telling)\\b))|(?:should|shall) (?:i|we) (?!\(telling)\\b)\\w+|when (?:do|should)|(?<!how )(?<!what )(?<!where )do (?:i|we) (?!need)\\w+|what (?:helps?|if|now|to do|happens)|what (?:do|can|could) (?:i|we|you) (?!\(telling)\\b)\\w+")
            || (has(text, "(?:they|he|she|who) (?:say|says|said)|is saying") && !has(text, "(?:how (?:do|can|should|could|would) (?:i|you|we)|how to) \(telling)"))
            || (has(text, "can (?:i|we)") && !has(text, "say|translate|how can (?:i|we)|(?:in|into) (?:\(anyLanguage))"))
    }

    /// Asking for words to say.
    private static func asksForWords(_ text: String) -> Bool {
        if has(text, "story|stories|essay|poem|song|article|lesson|homework") { return false }
        let rest = text.replacingOccurrences(of: "\\b(tell|show|give|teach) me\\b", with: " ", options: .regularExpression)
        return has(rest, "say|saying|translate|translation|phrases?|words? for|tell|(ask|asking|shout|yell|cry) for|ask (?!me|you|why|what)\\w+|request|explain (to|my|that|i|i'm)|let (\\w+ ){1,3}know|warn|show (the|a|them|him|her|my)|write (a|an|my) (\\w+ )?(card|note|sign|message|sentence)|(allergy|emergency) card")
            || namedLanguage(in: text) != .unsaid
    }

    /// The emergencies there is a line for, asked for as such. "How do I say my
    /// sister is a doctor?" and "tell the police about a theft" need other words.
    private static func needs(in text: String) -> [String] {
        let places: Set = ["ambulance", "doctor", "hospital", "pharmacy", "police"]
        return emergencies.filter { topic in
            guard has(text, topic.words) else { return false }
            guard places.contains(topic.key) else { return true }
            let every = emergencies.map(\.words).joined(separator: "|")
            let wanting = "(?:needs?|needed|want|get|find|call|calling|where|nearest|closest|see|send|fetch|for|say|saying|translate|request|there|and|also|or|plus|about)(?: (?:me|us|him|her|you|an?|the|to|is|for|nearest|closest|please|any|some|i|we|see|get|call|find|go|medical|word|open|\(every) (?:or|and)))* (?:\(topic.words))"
            return has(text, wanting) && (has(text, "where|find") || !has(text, "(?:\(topic.words)) (?:(?:is|are|was|were)(?! not (?:needed|necessary))|has|had|said|told|gave|will|exit|report)"))
        }.map(\.key)
    }

    /// "Say it more politely", "make it one sentence", with nothing new in it.
    /// Reworded by a small model, a right phrase becomes a wrong one.
    private static func isRewording(_ text: String) -> Bool {
        guard isRewordingIt(text) || has(text, "polite(ly)?|shorter|simpler|again|repeat|pronounce|pronunciation|rephrase|reword|rewrite|one sentence|more formal") else { return false }
        let filler = Set("say make put write turn combine join keep translate repeat shorten change phrase it that this them these those both polite politely shorter simpler longer clearer again pronounce pronunciation rephrase reword rewrite one a single sentence more less formal informal nicer slower slowly louder please can could would will you i we how do to into in the and now ok just instead very bit little all together whole thing for me once".split(separator: " ").map(String.init))
        return tokens(withoutLanguage(text)).allSatisfy(filler.contains)
    }

    private static func isRewordingIt(_ text: String) -> Bool {
        has(text, "(say|make|put|write|turn|combine|join|translate|repeat|shorten|change|rephrase) (it|that|this|them|these|those|both)|^repeat")
    }

    private static func withoutLanguage(_ text: String) -> String {
        text.replacingOccurrences(of: "\\b(\(anyLanguage)|\(anyPlace))\\b", with: " ", options: .regularExpression)
    }

    /// The same request in another language or put another way.
    private static func isSameAgain(_ text: String) -> Bool {
        isRewording(text) || isOnlyALanguage(text)
    }

    private static func isOnlyALanguage(_ text: String) -> Bool {
        guard wanted(in: text) != .unsaid else { return false }
        let filler = Set("and or now then ok okay yes what about how in into to the for please also same one do does you i we it that this say would be is can could instead a an language speaking people people's they speak there".split(separator: " ").map(String.init))
        let rest = tokens(withoutLanguage(text)).filter { !filler.contains($0) }
        // "In Bangkok": a place no list has.
        return rest.isEmpty || (rest.count == 1 && unlistedPlace(in: text) == rest[0])
    }

    private static func tokens(_ text: String) -> [String] {
        text.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map { $0.trimmingCharacters(in: ["'"]) }.filter { !$0.isEmpty }
    }

    /// Whether anything is left once every word this file understands is taken
    /// out: the kiwi in "nuts and kiwi". An unfamiliar word counts as something
    /// named, and so does a sign or an emoji.
    private static func namesMore(_ text: String) -> Bool {
        if text.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) { return true }
        // Named as a language, once. "Nuts and mandarin" names a fruit.
        var rest = text.replacingOccurrences(of: "\\b((in|into|to) )(\(anyLanguage)|\(anyPlace))\\b|\\b(\(anyLanguage)) (for|word|phrase)\\b", with: " ", options: .regularExpression)
        if has(text, "all?erg(y|ic) to (\(anyLanguage)|\(anyPlace))") { return true }
        for words in allergens.map(\.words) + emergencies.map(\.words) {
            rest = rest.replacingOccurrences(of: "\\b(\(words))\\b", with: " ", options: .regularExpression)
        }
        return tokens(rest).contains { !familiar.contains($0) }
    }

    private static let familiar = Set("""
        a an the this that these those it its i i'm im i've ive i'd me my mine we we're our us you you're your he he's him his she she's her they they're them their \
        is are am was be been being do does did don't can could would will should shall may might have has had having got get gets getting \
        how what what's whats where where's when who which why if in into to from of at on for with by about as and or but also both all any some every each only just too well plus \
        say says saying tell telling ask asking translate translation write explain speak speaks show phrase phrases word words sentence language please politely polite thanks thank hello hi \
        allergy allergies allergic alergic alergy allergen allergens intolerant intolerance intolerances celiac coeliac food foods severe severely serious seriously very really badly bad deadly mild highly extremely life threatening \
        kind kinds type types product products raw cooked cannot can't cant must avoid not eat eating drink react reacts makes make sick ill contain contains kill \
        someone somebody anyone people person man woman waiter waitress server chef cook staff restaurant hotel nurse medic son daughter child children kid kids baby toddler wife husband partner girlfriend boyfriend friend mom mum mother dad father sister brother grandma grandpa niece nephew cousin \
        add include warn know let card request live lives living going go trip travel traveling travelling visit visiting there here now right quick quickly fast urgent urgently immediately nearest closest near nearby find need needs want call help shout yell cry like way best
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    private static func isSomeoneElse(_ text: String) -> Bool {
        has(text, "(my|our|the|a|his|her|this|that) (\\w+ )?(son|daughter|child|children|kids?|baby|toddler|boy|girl|wife|husband|partner|girlfriend|boyfriend|friend|mom|mum|mother|dad|father|parent|sister|brother|grandma|grandpa|grandmother|grandfather|niece|nephew|cousin|aunt|uncle|colleague|student|man|woman|person)|he|she|he's|she's|they|they're|(someone|somebody) (is|has|here|who|can't|cannot)")
    }

    // MARK: Which language

    /// What the words are wanted in. A language that is named beats a country
    /// that is only mentioned, and two countries leave it open.
    private static func wanted(in text: String) -> Wanted {
        let named = namedLanguage(in: text)
        if named != .unsaid { return named }
        let abroad = has(text, "(in|visiting|going to|trip to|travell?ing to|flying to) (the )?(\(otherCountries))")
        let own = Set(Language.allCases.filter { has(text, $0.places) })
        if abroad || own.count > 1 { return .none(nil) }
        if let only = own.first { return .language(only) }
        return has(text, "say|translate|ask for") && unlistedPlace(in: text) != nil ? .none(nil) : .unsaid
    }

    /// "In Italian", "to Italian", "the Italian for", or nothing but "Italian".
    /// The last one named counts.
    private static func namedLanguage(in text: String) -> Wanted {
        let any = anyLanguage
        let patterns = [
            "(?:in|into) (?:the )?(\(any))\\b(?! (?:food|foods|cuisine|restaurants?|beans?|dish|dishes))",
            "(?<!allergic )(?<!alergic )(?<!allergy )(?<!intolerant )to (\(any))(?=[.?!,:;]|$| please)",
            "(\(any)) (?:for|words? for|phrase|translation|version)\\b",
            "^(?:(?:and|or|now|then|ok|what about|how about),? )*(\(any))(?:,? (?:please|then|now|instead))?[.?! ]*$",
        ]
        let whole = NSRange(text.startIndex..., in: text)
        let matches = patterns.compactMap { try? NSRegularExpression(pattern: "(?:^|\\b)" + $0) }.flatMap { $0.matches(in: text, range: whole) }
        guard let last = matches.max(by: { $0.range(at: 1).location < $1.range(at: 1).location }), let range = Range(last.range(at: 1), in: text) else { return .unsaid }
        let name = String(text[range])
        if let own = Language.allCases.first(where: { $0.name.lowercased() == name || ($0 == .chinese && name == "mandarin") }) { return .language(own) }
        return .none(name.capitalized)
    }

    /// The word after "in" when nothing here knows it, such as a city.
    private static func unlistedPlace(in text: String) -> String? {
        let usual = Set("pain trouble danger case public general advance person english england scotland wales london america usa uk canada australia ireland new school class charge bed hospital room car house home town city country front back order time total writing touch turn love half two one fact minutes hours days".split(separator: " ").map(String.init))
        for match in text.matches(of: /\bin (?:the )?([a-z']+)/) {
            let word = String(match.1)
            if !usual.contains(word), !familiar.contains(word), foods(in: word).isEmpty, topics(in: word).isEmpty { return word }
        }
        return nil
    }

    private static let anyLanguage: String = {
        let english = Locale(identifier: "en")
        let own = Set(Language.allCases.map { $0.name.lowercased() })
        // Names people use that the system spells another way, and one that is
        // an everyday word.
        let others = Set(Locale.LanguageCode.isoLanguageCodes.compactMap { english.localizedString(forLanguageCode: $0.identifier) }.map(plain))
            .union(["tagalog", "farsi", "cantonese", "haitian creole", "creole", "flemish", "mandinka", "taiwanese"])
            .subtracting(["even", "english"])
            .filter { $0.count > 2 && $0.allSatisfy { $0.isLetter || $0 == " " } }
        return (own.union(["mandarin"]).union(others)).sorted { ($0.count, $0) > ($1.count, $1) }.joined(separator: "|")
    }()

    private static let anyPlace = Language.allCases.map(\.places).joined(separator: "|") + "|" + otherCountries

    /// Countries with no lines for their language. Those where English will do
    /// are left out.
    private static let otherCountries: String = {
        let english = Locale(identifier: "en")
        let own = Language.allCases.map(\.places).joined(separator: "|").split(separator: "|").map(String.init)
        return Locale.Region.isoRegions
            .filter { !["US", "GB", "IE", "AU", "NZ", "CA"].contains($0.identifier) }
            .compactMap { english.localizedString(forRegionCode: $0.identifier) }
            .map(plain).filter { !own.contains($0) }
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|") + "|turkey|holland|czech republic|ivory coast|burma"
    }()
}
