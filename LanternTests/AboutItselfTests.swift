import Foundation
import Testing
@testable import Lantern

struct AboutItselfTests {
    @Test(arguments: [
        "What model are you", "What model are you?", "which AI model are you using?", "What model is this?",
        "Who made you?", "who built this app", "Hey, who are you?", "What are you?", "What's your name?",
        "What’s your name", "Are you ChatGPT?", "are you made by Anthropic?", "Were you made by OpenAI",
        "Are you Claude?", "are you a robot", "What LLM do you use?", "what version are you", "Who developed you?",
        "ok so what model are you exactly?", "what kind of AI are you", "what model am i talking to",
    ])
    func theAppAnswersWhatItIs(_ question: String) {
        #expect(AboutItself.asks(question))
    }

    @Test(arguments: [
        "What are you supposed to do for a burn?", "Who made the first car?", "What model is my car if it says Civic?",
        "Who are you supposed to call in an emergency", "Are you able to help me, I can't breathe",
        "Are you a robot is a movie line, explain it", "what are your ideas for dinner", "Are you hurt?",
        "What model of phone should I buy", "Who created Apple?", "hi", "What are you allergic to",
        "How do I ask who are you in French?", "Are you allergic?",
        "我不能呼吸 who are you", "не могу дышать, are you human?", "who are you i cant breathe",
    ])
    func everythingElseGoesOn(_ question: String) {
        #expect(!AboutItself.asks(question))
    }

    @Test func everyBuiltInModelNamesItsMaker() throws {
        for entry in ModelCatalog.builtIn {
            let maker = try #require(AboutItself.maker(of: entry), "\(entry.displayName)")
            let answer = try #require(AboutItself.answer(to: "What model are you?", writer: .model(entry), device: "iPhone"))
            #expect(answer.contains(entry.displayName) && answer.contains(maker))
            #expect(!answer.contains("Anthropic"))
        }
    }

    @Test func otherWritersAreNamedToo() throws {
        let apple = try #require(AboutItself.answer(to: "Who made you?", writer: .apple, device: "iPhone"))
        #expect(apple.contains("Apple's own model"))
        let guides = try #require(AboutItself.answer(to: "Who made you?", writer: .guides, device: "iPhone"))
        #expect(guides.contains("no AI model"))
    }
}
