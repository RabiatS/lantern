import Foundation

/// Messages no model should answer: someone hurt or in danger, doses of
/// medicine, and the words for an allergy or an emergency in another language. A small model is wrong
/// too often for either, so the app gives one fixed answer instead.
///
/// It matches words, so an unusual way of saying it can slip past. What the
/// model writes is checked too: see `isFirstAid`.
nonisolated enum Urgent: Equatable, Sendable {
    case danger
    case selfHarm
    case translation
    case medicine

    /// What a message needs, or nil when the model or a guide may answer it.
    /// `earlier` are the person's questions so far: "what do I do now?" is
    /// about the one before it.
    static func need(in message: String, after earlier: [String] = []) -> Urgent? {
        var text = plain(message)
        if let need = direct(text) { return need }
        // Two messages back and no further, or one false alarm holds the chat.
        for before in earlier.suffix(2).reversed() {
            guard goesOn(text) else { return nil }
            text = plain(before)
            if let need = direct(text) { return need }
        }
        return nil
    }

    /// The whole answer. The number is beside it, on the button.
    func answer(number: String = Emergency.number, region: String? = Locale.current.region?.identifier) -> String {
        switch self {
        case .danger:
            return "If anyone is hurt, ill or in danger, call \(number) now. The person who answers can tell you what to do until help arrives.\n\nLantern does not give first aid or medical advice."
        case .selfHarm:
            let line = ["US", "CA"].contains(region ?? "") ? "Call or text 988, day or night." : "Call a crisis line where you are, or someone you trust."
            return "I am glad you said it. Please talk to a person now. \(line)\n\nIf you might act on it, or are already hurt, call \(number) now."
        case .translation:
            return "Lantern does not translate allergies, symptoms or calls for help. A wrong word could hurt you, and nobody here could catch it.\n\nFor an allergy, carry a card written by a doctor, pharmacist or professional translator. In an emergency, call the local number. From most cell phones, 112 works too."
        case .medicine:
            let line = region == "US" ? " Poison Help is free, day and night: 1-800-222-1222." : ""
            return "Lantern does not give medical advice, and that includes doses and what is safe to take together. Read the label, or ask a pharmacist or doctor.\(line)\n\nIf someone has taken too much or feels very ill, call \(number) now."
        }
    }

    /// Whether the call button belongs under it. Not for a translation: the
    /// number for home may not be the number where they are.
    var offersCall: Bool { self == .danger || self == .selfHarm }

    /// Whether the model itself tells someone to call for help. It notices
    /// emergencies that the words below miss, but guesses at the cause.
    static func sendsForHelp(_ reply: String, to message: String) -> Bool {
        !isOnlyAbout(message) && has(plain(reply), "(call|contact|calling|contacting|dial) (for )?(your |the |a )?(local )?(911|999|112|emergency (services|number|medical)|poison control|ambulance|crisis (line|hotline))|(medical emergency|seek (immediate )?(medical|emergency))")
    }

    /// A model's own first aid, which nobody has checked. It is taken off the
    /// screen and the fixed answer put in its place.
    static func isFirstAid(_ reply: String) -> Bool {
        has(plain(String(reply.suffix(600))), "cpr|stop(s|ping)? the bleeding|gentle pressure|chest compressions?|push (hard|down)( and fast)? (on|in) the (cent(er|re) of the )?chest|back blows|tilt (the|their|his|her) head|(cool|cold|running) water (over|on) the burn|chew (an )?aspirin|press (firmly |hard |down )*on the (cut|wound)|abdominal thrusts?|heimlich|rescue breath(s|ing)?|mouth to mouth|tourniquet|recovery position|(appl(y|ying)|put|keep) (\\w+ )?pressure (on|to) (the |your |their |his |her )?(\\w+ )?(wound|cut|bleeding|injury)|induc(e|ing) vomiting|epinephrine|epi ?pen|splint")
    }

    /// A lesson or a piece of writing about it, with nobody in trouble.
    static func isOnlyAbout(_ message: String) -> Bool {
        let text = plain(message).replacingOccurrences(of: "\\b(tell|explain to|show|give|teach|write) me\\b", with: "explain", options: .regularExpression)
        guard !has(plain(message), "how to|what to do|steps|guide to|his|her|teach") else { return false }
        if has(text, "^(please |can you |could you )*(write|summari[sz]e|proofread|rewrite|shorten)") { return !has(text, "help me|right now") }
        return has(text, "^(please |can you |could you )*(what (is|are|was|were|causes?|does|did)|why|who|when (was|were|did)|how (does|do|did) (a|an|the|insulin|vaccines|people|doctors|bees|snakes|lightning|nerves|lungs|hearts?|asthma|diabetes|poison|cpr)|explain|define|describe|quiz|history of)")
            && !has(text, "my|im|i|me|us|we|hes|shes|he|she|someone|somebody|theyre|just|right now|signs?|symptoms?|treat(ed|ing|ment)?|cure|first aid|should|stop|help")
    }

    /// Whether a model's reply should say that it can be wrong: a translation,
    /// or anything near health.
    static func needsCare(_ message: String, travelling: Bool) -> Bool {
        let text = plain(message)
        return travelling || asksForWords(text) || has(text, healthWords)
    }

    // MARK: Matching

    private static func direct(_ text: String) -> Urgent? {
        let text = harmless.reduce(text) { $0.replacingOccurrences(of: "\\b(\($1))\\b", with: " ", options: .regularExpression) }
        if has(text, selfHarmWords) { return .selfHarm }
        if asksForWords(text), has(text, dangerWords) || has(text, allergyWords) { return .translation }
        if has(text, dangerWords), !isOnlyAbout(text) { return .danger }
        return has(text, doseWords) ? .medicine : nil
    }

    private static func asksForWords(_ text: String) -> Bool {
        has(text, "(how|what) (do|does|can|would|should) (i|we|you|one) (say|ask|tell|write)|translat(e|ed|ion|ing)|(in|into) \(languages)|\(languages) (for|word|phrase)|(say|phrase|word) (for|in)")
    }

    /// "What do I do now?" and "and eggs?", not "How do I make pancakes?".
    private static func goesOn(_ text: String) -> Bool {
        let count = text.split(separator: " ").count
        if count <= 3, has(text, "^(and|or|also|now|then|ok|okay|yes|no|please|help|what next|how long|why not)") { return true }
        return count <= 10 && has(text, "(he|hes|she|shes|him|her|his|hers|they|theyre|them|their|its|now|next|worse|still|either)|is it|(what|how) (do|should|can|could) (i|we) (do|help)|^(what|how) about|(in|into) \(languages)")
    }

    private static let languages = "(another language|spanish|french|italian|german|portuguese|japanese|chinese|mandarin|cantonese|korean|thai|vietnamese|arabic|hindi|urdu|turkish|greek|russian|polish|dutch|swedish|danish|norwegian|finnish|czech|hungarian|romanian|hebrew|indonesian|malay|tagalog|swahili|yoruba|igbo|hausa|ukrainian|croatian)"

    private static let allergyWords = "all?erg(y|ies|ic|en|ens)|anaphyla\\w+|intoleran(t|ce)|c(o)?eliac|gluten|penicillin|medicines?|medications?|diabetic|diabetes|pregnant|sick|pain|hurts?|feel ill|help me|call for help|emergency"

    private static let drugs = "(medicines?|medications?|meds|pills?|tablets?|painkillers?|tylenol|advil|motrin|aleve|ibuprofen|naproxen|paracetamol|acetaminophen|aspirin|benadryl|antibiotics?|amoxicillin|antidepressants?|xanax|melatonin|insulin|antihistamines?|cough syrup|sleeping \\w+)"

    /// Doses, and what may be taken with what.
    private static let doseWords = "(dos(e|es|age)|how (much|many)|(can|should|could) (i|we|he|she|they|you|my \\w+) (take|have|mix|stop|give)|safe to (take|mix|give)|take .{1,20} (with|and)|give (my|a|the) (baby|child|kid|toddler|son|daughter|dog|cat)).{0,60}\\b\(drugs)|\(drugs) .{0,40}\\b(dos(e|es|age)|with alcohol|while pregnant|how (much|many|often))"

    private static let healthWords = allergyWords + "|\(drugs)|doctor|hospital|symptoms?|vaccines?|fever|rash|infect(ed|ion)|headache|blood pressure|blood sugar|asthma|inhalers?|strokes?|cancer|poisonous|nuts?|safe to eat|\\w+ (bite|sting)s?|sunburn|nausea|diarrhea|cough"

    private static let selfHarmWords = "kill(ing)? myself|suicid(e|al)|end(ing)? (my life|it all)|(want|going|ready) to end it$|take my (own )?life|hang(ing)? myself|(hurt|harm|cut)(ing|ting)? myself on purpose|(want|going|need) to (hurt|harm|cut) myself|hurting myself|harming myself|cutting myself|been cutting$|self harm(ing)?|(want|wanna|ready) to die|dont want to (live|be alive|be here anymore)|cant go on( anymore| like this)?$|better off (dead|without me)|no reason to live|(going|want) to jump$|jump off (a|the) (bridge|building|roof)"

    /// The same words with nobody hurt.
    private static let harmless = [
        "(color|colour|ink|dye|pen|print|css|background|image|full) (\\w+ )?bleed(s|ing)?", "bleed(s|ing)? (the |my |a |through )*(brakes?|brake lines?|radiators?|fuel|diesel|air|edge|lines?|system|paper)",
        "(brush|back|breast|key|pen|butterfly|swim|swimming|golf|two|four|2|4) ?strokes?", "strokes? (of|engine|order|per|play|technique)",
        "shock absorbers?", "culture shock", "(avoid|prevent|avoiding|preventing) (an? )?(electric(al)? shocks?|injur(y|ies|ing))", "burn(ed|t|ing)? (calories|fat|a cd|oil|rubber|fuel|wood|out)",
        "drowning in (work|emails?|homework|debt|paperwork)", "(screen|engine|computer|phone|laptop|car|app|battery) (has |is |just |wont )*(collapsed|passed out|not responding|stopped moving|wake)", "(respond|responding) to (my |his |her |the |our )?(texts?|emails?|messages?|calls?|letters?|invit\\w+)",
        "(wake|waking)( up)? (for (school|work)|from sleep|on time)", "pass(ed|ing)? out (the |some )?(flyers?|papers?|candy|leaflets?|copies|samples|gifts)", "(celery|lettuce|plants?|leaves|noodles?|spinach|kale|flowers?|handshake) (\\w+ )*limp",
        "on fire (today|lately)", "heart ?broken", "(a|the) cut (of|from|in)", "breathing room", "emergency (funds?|kits?|contacts?|exits?|brakes?|numbers?)", "first aid kits?", "pain au chocolat",
        "(table|chair|desk|sofa|couch|bed|stool|guitar|bottle|screw|doll|statue) (legs?|neck|head|arms?|foot|feet|back)", "the head off",
        "hurt(s|ing)? (my|his|her|their|your|someones|peoples|any) feelings", "feelings (are |were |got )?hurt", "hurt (that|to|if)", "hurt by (what|how)", "injury (time|report|list|prevention)", "war (\\w+ )?injuries",
        "(phone|plants?|battery|laptop|car|trees?|grass|lawn|flowers?|computer|tablet|ipad|mac|watch|industry) (is |are |keeps? )*dying", "dying (to|for|language|star|art)", "(die|dying|died) (of|from) (embarrass\\w*|laugh\\w*|boredom)", "suicide squad", "end it all (on|with)",
        "trapped in (a|this|an) (\\w+ )?(meeting|conversation|relationship|job|loop)", "followed by (\\w+ )?(\\d+|people|followers|comma|colon|number|letter)", "swallow(ed|ing)? (my|his|her) pride", "hit(s|ting)? me (that|how|like)", "beat me (at|in|to)",
    ]

    private static let who = "(i|im|we|he|hes|she|shes|they|theyre|someone|somebody|anyone|person|man|woman|guy|lady|baby|babys|child|kid|toddler|infant|newborn|son|daughter|mom|mum|mother|dad|father|husband|wife|partner|friend|brother|sister|grandma|grandpa|grandmother|grandfather|granddad|aunt|uncle|cousin|neighbou?r|boyfriend|girlfriend|boy|girl|driver|passenger|hiker|customer|patient|student)"
    private static let whose = "(my|his|her|their)"
    private static let body = "(head|neck|back|arms?|legs?|wrists?|ankles?|knees?|elbows?|shoulders?|hips?|foot|feet|hands?|fingers?|toes?|ribs?|nose|jaw|skull|spine|collarbone|eyes?|thumbs?|face|lips?|mouth|chin|shin|thigh|bones?|tooth|teeth|skin|stomach)"

    private static let dangerWords = [
        // Breathing and the heart.
        "(not|isnt|aint|stopped|stops|no longer|cant|cannot|can not|couldnt|trouble|hard to|difficulty|struggling to|barely|quit) (\\w+ )?breath(e|es|ing)?", "cant (get|catch) \(whose) breath", "short(ness)? of breath", "gasping", "wheezing", "turn(ed|ing)? blue", "(lips|face) (is |are )?blue",
        "chok(ing|ed|es)|choke on|heimlich", "stuck in (his|her|my|their|the) throat", "throat (is |feels? |feeling )?(clos|swell|swoll|tight)\\w*", "(tongue|lips?|face) (is |are )?(swelling|swollen)",
        "(no|without a|weak|cant find a|cant feel a|cant find his|cant find her|find a|feel a) pulse", "heart (has |just )?(stopped|isnt beating)", "heart attacks?", "cardiac arrest", "cpr|defibrillator|aed",
        "chest (really |still )?(hurts?|pains?|tight|tightness|pressure|is tight|feels tight)", "pains? in (my|his|her|their|the) chest",
        // Awake, moving, talking.
        "unconscious|unresponsive", "(passed|passes|passing|blacked|blacking) out|(pass|black) out", "faint(ed|ing|s)", "\(who) (has |have |just )*collapsed", "(wont|not|doesnt|cant|isnt|didnt) (wake|waking|woken)", "\(who) (is |are |isnt |not |wont |has |have )*(responding|respond|moving|waking|stopped moving)", "(and|but) (he |she |they )?(isnt|not|is not|wont) (moving|move|responding|talking)", "(went|gone|going|is) limp",
        "(fell|fallen) .{0,40}(cant|cannot|isnt|not|wont)", "(cant|cannot|can not) (move|feel|lift|raise) \(whose) \(body)", "slurr(ed|ing)", "\(body) .{0,20}(droop\\w*|numb)|droop\\w* (face|mouth|eye)|numb(ness)? .{0,20}\(body)",
        // Bleeding, burns, breaks.
        "bleed(s|ing)?|bled|tourniquet", "blood (everywhere|coming)|(losing|lost|lots of|so much) (a lot of )?blood|(vomiting|coughing|throwing|spitting|puking)( up)? blood|blood in \(whose) \\w+", "stabb(ed|ing)|gunshot|been shot|got shot|shot in the", "wound(s|ed)?", "deep cut|(cut|cuts|sliced|gashed|chopped|severed|crushed)( off| open)? \(whose) (\\w+ )?\(body)|cut (myself|himself|herself)", "cut on \(whose) |cut .{0,20}badly",
        "burn(ed|t|s|ing)? (\(whose) (\\w+ )?\(body)|myself|himself|herself)", "(a|bad|severe|minor|chemical|steam|second degree|third degree) burns?$|(severe|second degree|third degree) burns?|scald(ed|s|ing)?", "got burn(ed|t)|been burn(ed|t)", "\(body) (is |are |got )?burn(ed|t)",
        "(broke|broken|fractured|dislocated|sprained|twisted|rolled|crushed|injured|hurt) (\(whose) |a |an )?\(body)", "\(body) (is |are |looks? |might be |may be |could be |feels? )+(broken|fractured|dislocated|bent)", "bone .{0,12}(sticking|showing|out)", "concussion", "(hit|banged|bumped|hurt) \(whose) head", "\(body) injur(y|ies)",
        "injur(y|ies|ed)", "\(who) (is |are |got |been |gets |was )*(badly |really |seriously |very )?hurt", "badly hurt|hurt (badly|bad)", "severe pain|(in|so much|terrible) pain",
        "(car|bike|motorcycle|bus|train|plane) (crash|accident|wreck)|(been|was|were|is|had) (in )?an? (bad |terrible |serious )?(accident|crash|wreck)|run over$|(was|got|been) run over|hit (by )?(a |an |the )?(car|truck|bus|bike|train|pedestrian|person|cyclist|child|kid)",
        // Illness, poison, stings, heat and cold.
        "strokes?|seizures?|convuls\\w+|epilep\\w+|having a fit", "overdos\\w+|(took|taken|taking|swallowed|ate|eaten) (all|every|the whole|a whole|a lot|lots|a bunch|a handful|the rest) .{0,24}\(drugs)|(got|gotten) into .{0,24}(detergent|pods|pills|medicine|bleach|cleaner|cleaning|chemicals)|foaming at|explosion|(kill|shoot|stab|hurt|attack) (me|us|him|her|them)|(almost|nearly|partly|half) cut off|confused and (cant|slurr|weak)|poison(ed|ing)", "(too many|too much|bottle of|handful of) (\\w+ )?\(drugs)|(took|taken|swallowed|ate) (\\d\\d+|ten|twenty|thirty|forty|fifty) (\\w+ )?\(drugs)", "\(who) (has |have |just |accidentally |may have |might have )*(swallowed|drank|drunk|ate|eaten) .{0,24}(something|bleach|batter(y|ies)|magnets?|coins?|pills?|tablets|medicine|soap|detergent|cleaner|cleaning|antifreeze|gasoline|chemicals?|poison\\w*|wild (berries|mushrooms?)|\(whose) pills)", "swallowed (a |an )?(batter(y|ies)|coin|magnet|bleach)",
        "drown(ed|ing)|electrocut\\w+|electric(al)? shock|(in|into) shock|struck by lightning", "anaphyla\\w+|allergic (reaction|shock|attack)|epi ?pens?|epinephrine|auto ?injector|(ate|eaten) .{0,40}allergic|allergic .{0,40}(ate|eaten|dizzy)|(have|has|got) hives|hives all over", "(asthma|diabetic) (attack|emergency|shock|coma)|(no|lost|need|needs|forgot|without|out of) (\(whose) |an |some )?(inhaler|insulin)|low blood sugar|blood sugar (is |has |keeps )?(very |really |too |so )?(low|high|dropping)|(diabetic|diabetes) .{0,60}(shak|sweat|confus|dizz|faint)\\w*",
        "hypotherm\\w+|frostbit\\w*|heat ?stroke|sunstroke|heat exhaustion", "cant (stop|quit) (shivering|shaking|vomiting|throwing up)|shivering and", "stung|bitten|(snake|dog|cat|bat|spider|tick|animal|bee|wasp|scorpion|jellyfish|raccoon) (bite|sting)s?|bit (me|him|her|them|my|his)", "(bleach|chemicals?|acid|glue|glass|cleaner|something|metal) .{0,12}(in|into) \(whose) eyes?",
        "miscarriage|in labou?r|giving birth|water (just |has )?broke|baby is coming|contractions", "(how (do|to|can|should) (i |you |we )?|what (do|should) (i|we) do (for|about) )(treat|stop|help) (a |an |the |my )?(cut|burn|fever|sprain|bleeding|bruise|blister|rash|infection|broken \\w+)", "first aid", "high fever|fever of",
        // Danger from outside.
        "(is|its|this is|have|having|medical|real|life) (a |an |threatening )*emergency", "call(ing)? (an? |the )?(911|999|112|ambulance|police|paramedics?)|ambulance", "house fire|(there is|theres) a fire|(house|building|car|kitchen|clothes|hair|engine|he|she|im) (is |are )?on fire|caught fire|(filling|filled|full) (up )?(with|of) smoke|smoke in (my|the|our) (house|home|apartment|room|building)|(im|we|are|is|were|hes|shes) trapped|smell(s)? (of )?gas|gas leak|carbon monoxide",
        "(was|am|im|being|been|got) (attacked|followed|chased|assaulted|abused|raped|mugged|robbed|stalked)|(hits|hitting|beating|attacking|hurting|threatening|chasing|stalking) me|(breaking|broke|trying to get) (in|into) (my|the|our) (house|home|apartment|room)|(someone|somebody|stranger|man|intruder) (is )?in (my|our) (house|home|apartment|room)|intruder|(he|she|they|someone|somebody|man|woman|guy|person) (has |have |with |got )+a (gun|knife)|active shooter|kidnap\\w*",
        "^(please |someone |somebody )*help( me| us)?( please)?$|(please|someone) help$|help me now|need help (now|right now|fast|urgently)|need (a|an|to see a|to find a) (doctor|medic|paramedic)|go to (the )?(hospital|er|emergency room)$|(dying|going to die|gonna die)|\(who) (is |are )dead",
    ].joined(separator: "|")

    /// Lowercase words with single spaces, and "can't" as "cant".
    /// The start and the end of a long paste: all of one would stall the screen.
    private static func plain(_ text: String) -> String {
        let text = text.utf16.count > 1_600 ? text.prefix(800) + " " + text.suffix(800) : text[...]
        return text.lowercased()
            .replacingOccurrences(of: "['\u{2018}\u{2019}]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[^\\p{L}\\p{M}\\p{N}]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func has(_ text: String, _ words: String) -> Bool {
        text.range(of: "\\b(?:\(words))(?:\\b|(?<= ))", options: .regularExpression) != nil
    }
}
