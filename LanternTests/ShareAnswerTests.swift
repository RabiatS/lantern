import Foundation
import ImageIO
import SwiftUI
import Testing
@testable import Lantern

@MainActor
struct ShareAnswerTests {
    @Test func textSaysWhereItCameFrom() {
        let shared = SharedAnswer(question: "Why?", answer: "**Because** it is.", guide: nil)
        #expect(shared.text.hasPrefix("“Why?”\n\nBecause it is.\n\nLantern. Written by AI"))
        let guide = SharedAnswer(question: nil, answer: "1. Press hard.", guide: "First aid")
        #expect(guide.text.hasSuffix("From the first aid guide in Lantern."))
    }

    @Test(arguments: [ColorScheme.light, .dark]) func theCardHoldsAWholeGuidePage(_ scheme: ColorScheme) throws {
        let page = try #require(GuideLibrary().passages(in: .firstAid).max { $0.text.count < $1.text.count })
        let shared = SharedAnswer(question: "What do I do?", answer: ReplyBlocks.numbered(fromGuide: page.text), guide: "First aid")
        #expect(shared.fitsCard)
        let png = try #require(AnswerCard.picture(of: shared, scheme: scheme)).png
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 1170)
        #expect(image.height > 1200)
        try png.write(to: URL.temporaryDirectory.appending(path: "card-\(scheme).png"))
        print("== card \(URL.temporaryDirectory.path)")
    }
}
