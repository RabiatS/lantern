import SwiftUI
import Testing
@testable import Lantern

/// Draws a reply as it arrives and checks that words already on the screen
/// stay where they are.
@MainActor
struct StreamingSteadinessTests {
    nonisolated static let prose = "Keep the phone in the shade when you can, because heat slows everything down and a warm battery wears out sooner than a cool one. If it feels hot to the touch, let it rest for a few minutes before you ask for something long."
    nonisolated static let list = "Here are some ideas:\n\n1. Walk along the river before breakfast. It is quiet then and the light is good.\n2. Pack sandwiches, fruit and plenty of water for everybody who is coming along with you, and something warm to wear in the evening.\n3. Bring a map."
    nonisolated static let bold = "Try these:\n\n1. **Check the tyres**: look for cuts, bulges and anything stuck in the tread.\n2. **Look underneath the car:** a dark puddle can mean an oil leak.\n\nThat **should be enough** for now."
    nonisolated static let bullets = "You will need:\n\n- **Water**: two litres each\n- A warm layer for the evening, even in the summer months\n- Something to eat\n\n## Afterwards\nPut it all away."

    /// Ink that was there in one frame and gone in the next.
    static func jumps(_ text: String) -> Int {
        var last: [UInt8] = [], count = 0, shown = ""
        var end = text.startIndex, size = 0
        while end < text.endIndex {
            size += 1
            end = text.index(end, offsetBy: 2 + size % 4, limitedBy: text.endIndex) ?? text.endIndex
            shown = String(text[..<end])
            let now = ink(shown)
            if !last.isEmpty {
                let lost = zip(last, now).reduce(0) { $0 + ($1.0 > 90 && $1.1 < 30 ? 1 : 0) }
                if lost > 12 {
                    count += 1
                    print("JUMP lost=\(lost) after …\(shown.suffix(34).debugDescription)")
                }
            }
            // An empty view draws as a placeholder picture, not as nothing.
            last = ReplyBlocks.parse(writing: shown).isEmpty ? [] : now
        }
        return count
    }

    static func ink(_ text: String) -> [UInt8] {
        let width = 362, height = 700
        let view = ReplyText(text: text, isStreaming: true)
            .frame(width: CGFloat(width), height: CGFloat(height), alignment: .topLeading)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let image = renderer.cgImage else { return pixels }
        pixels.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    /// The whole page once slid left by its margin as the reply grew.
    @Test func thePageNeverSlidesSideways() async throws {
        let app = AppState()
        let host = UIHostingController(rootView: ChatTranscript().environment(app))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let words = [Self.prose, Self.list, Self.bold, Self.bullets, Self.prose, Self.list].joined(separator: "\n\n").split(separator: " ")
        var worst: CGFloat = 0, deepest: CGFloat = 0
        for count in 1 ... words.count {
            app.seedPreviewWriting(words.prefix(count).joined(separator: " "))
            try await Task.sleep(for: .milliseconds(20))
            for scroll in Self.scrollViews(in: window) {
                worst = max(worst, abs(scroll.contentOffset.x))
                deepest = max(deepest, scroll.contentOffset.y)
            }
        }
        #expect(deepest > 100, "the page should have followed the reply down")
        #expect(worst < 0.5)
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { child in
            ((child as? UIScrollView).map { [$0] } ?? []) + scrollViews(in: child)
        }
    }

    @Test(arguments: [prose, list, bold, bullets])
    func wordsOnTheScreenStayPut(_ reply: String) {
        #expect(Self.jumps(reply) == 0)
    }
}
