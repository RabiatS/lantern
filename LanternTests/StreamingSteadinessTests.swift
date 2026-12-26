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

    /// Whole turns in the real screen: once a question is in place, nothing on
    /// the page may move until the next one, however the reply grows or ends.
    @Test(.timeLimit(.minutes(1))) func thePageHoldsStillThroughAWholeChat() async throws {
        let app = AppState()
        let host = UIHostingController(rootView: ChatView().environment(app))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for (turn, reply) in [Self.prose, Self.list, "Yes.", Self.bullets, Self.prose + "\n\n" + Self.list + "\n\n" + Self.bold].enumerated() {
            app.seedPreviewAsk("Question number \(turn + 1), long enough to look like a real one")
            // The question travels to its place.
            try await Task.sleep(for: .milliseconds(900))
            var path: [CGFloat] = [], sideways: CGFloat = 0
            func note() {
                // The page once slid left by its margin as a reply grew.
                sideways = max(sideways, Self.scrollViews(in: window).map { abs($0.contentOffset.x) }.max() ?? 0)
                path.append(Self.scrollViews(in: window).map { $0.contentOffset.y + $0.adjustedContentInset.top }.max() ?? 0)
            }
            note()
            let words = reply.split(separator: " ", omittingEmptySubsequences: false)
            for count in stride(from: 1, through: words.count, by: 3) {
                app.seedPreviewWriting(words.prefix(count).joined(separator: " "))
                for _ in 0 ..< 3 { try await Task.sleep(for: .milliseconds(16)); note() }
            }
            app.seedPreviewWriting(reply)
            app.seedPreviewFinish()
            for _ in 0 ..< 50 { try await Task.sleep(for: .milliseconds(16)); note() }
            let steps = zip(path, path.dropFirst()).map { $1 - $0 }.filter { abs($0) > 1 }
            print("== turn \(turn + 1): \(steps.count) moves, back up \(steps.filter { $0 < 0 }.count), biggest \(Int(steps.map(abs).max() ?? 0)), start \(Int(path.first!)) end \(Int(path.last!))")
            #expect(steps.isEmpty)
            #expect(sideways < 0.5)
        }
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
