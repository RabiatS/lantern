import Foundation

/// What a model is good for, said before its name. "Sees photos" helps someone
/// choose; "Qwen2-VL 2B" does not.
nonisolated extension ModelEntry {
    var job: String {
        switch id {
        case ModelCatalog.llama3_2_1B.id: "Everyday"
        case ModelCatalog.qwen2_5_1_5B.id: "Logic and code"
        case ModelCatalog.llama3_2_3B.id: "Thinks harder"
        case ModelCatalog.phi3_5Mini.id: "Works it out"
        case ModelCatalog.llama3_1_8B.id: "Largest"
        case ModelCatalog.smolVLM500M.id: "Sees photos, small"
        case ModelCatalog.qwen2VL2B.id: "Sees photos"
        default: displayName
        }
    }

    var jobSummary: String {
        switch id {
        case ModelCatalog.llama3_2_1B.id: "Quick answers, short lists, first aid"
        case ModelCatalog.qwen2_5_1_5B.id: "As quick, and better at sums and code"
        case ModelCatalog.llama3_2_3B.id: "Slower, better at tricky questions"
        case ModelCatalog.phi3_5Mini.id: "Good at problems with several steps"
        case ModelCatalog.llama3_1_8B.id: "The most able one here, and the slowest"
        case ModelCatalog.smolVLM500M.id: "Reads signs and labels, simply"
        case ModelCatalog.qwen2VL2B.id: "Looks at a picture and explains it"
        default: seesPhotos ? "A model you added. It sees photos" : "A model you added"
        }
    }
}

nonisolated extension Verdict {
    /// The green light in two or three words.
    var words: String {
        switch self {
        case .go: "Fits easily"
        case .caution: "A tight fit"
        case .no: "Will not run here"
        }
    }

    var reason: String? {
        switch self {
        case .go: nil
        case .caution(let why), .no(let why): why
        }
    }
}
