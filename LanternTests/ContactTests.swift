import Foundation
import Testing
@testable import Lantern

struct ContactTests {
    @Test func anAnswerCannotChangeWhoAReportGoesTo() throws {
        let url = Contact.report(answer: "a&bcc=someone@example.com?to=x#\n😀 é", writer: "Llama 3.2 1B")
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.path == Contact.email)
        #expect(parts.queryItems?.map(\.name) == ["subject", "body"])
        #expect(parts.queryItems?.last?.value?.contains("a&bcc=someone@example.com?to=x#\n😀 é") == true)
    }

    @Test func aLongAnswerIsShortened() {
        let url = Contact.report(answer: String(repeating: "word ", count: 5000), writer: "Llama")
        #expect(url.absoluteString.count < 6000)
    }
}
