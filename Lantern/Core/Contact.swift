import Foundation

/// How people reach the person who makes Lantern, and where the promises are
/// written down.
nonisolated enum Contact {
    static let email = "rabiat.dev@gmail.com"
    static let privacy = URL(string: "https://rabiats.github.io/lantern-site/privacy")!
    static let support = URL(string: "https://rabiats.github.io/lantern-site/support")!

    static let message = mail(subject: "Lantern", body: "")

    /// A report is an email the person reads and sends themself. Lantern has no
    /// server for it to go to, and nothing leaves until they press Send.
    static func report(answer: String, writer: String) -> URL {
        let shown = answer.count > longest ? answer.prefix(longest) + "..." : answer[...]
        return mail(subject: "Report a Lantern answer", body: "What is wrong with this answer?\n\n\n\nModel in use: \(writer)\n\nThe answer:\n\(shown)\n")
    }

    /// Some mail apps drop a longer address.
    private static let longest = 1200

    private static func mail(subject: String, body: String) -> URL {
        // Letters and digits only, so a "&" or "?" in an answer stays in the
        // body and cannot add a recipient.
        func safe(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        return URL(string: "mailto:\(email)?subject=\(safe(subject))" + (body.isEmpty ? "" : "&body=\(safe(body))"))!
    }
}
