import SwiftUI

/// Lantern's look: one design in two modes. Daylight is a soft white, Midnight
/// is true black, and every colour is a named asset with both appearances, so
/// nothing here branches on the colour scheme.
///
/// Two rules carry it. Warm means light: only the lantern, live readings and
/// the step you are on are warm, and buttons stay black or white. Glass is for
/// controls: words sit on plain ground, so they read in the sun.
enum Theme {
    static let background = Color("LanternBackground")
    static let surface = Color("LanternSurface")
    /// Quiet fills: the bubble around a question, a secondary button.
    static let fill = Color("LanternSurfaceRaised")
    static let ink = Color("LanternInk")
    static let muted = Color("LanternMuted")
    static let hairline = Color("LanternHairline")
    /// Primary buttons: ink, with the ground's colour on top.
    static let accent = Color("LanternAccent")
    static let onAccent = Color("LanternOnAccent")
    static let flame = Color("LanternFlame")
    /// The flame darkened until text in it passes contrast on white.
    static let flameText = Color("LanternFlameText")
    static let glow = Color("LanternGlow")
    static let danger = Color("LanternDanger")
    static let call = Color("LanternCall")
    static let good = Color("LanternGood")

    enum Radius {
        static let card: CGFloat = 24
        static let bubble: CGFloat = 22
        static let composer: CGFloat = 26
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        /// The margin words keep from the edge of the screen.
        static let page: CGFloat = 20
        static let xl: CGFloat = 24
    }

    /// The type scale. On a phone these are the system's own text styles, so
    /// they follow the person's text size. macOS text styles are small, meant
    /// for dense windows, so the Mac gets sizes of its own to be read at.
    enum Face {
        #if os(macOS)
        static let title = Font.system(size: 36)
        static let reading = Font.system(size: 26)
        static let lead = Font.system(size: 22)
        static let step = Font.system(size: 19)
        static let head = Font.system(size: 15, weight: .semibold)
        static let text = Font.system(size: 16)
        static let small = Font.system(size: 14)
        static let note = Font.system(size: 14)
        static let fine = Font.system(size: 13)
        #else
        static let title = Font.largeTitle
        static let reading = Font.title
        static let lead = Font.title2
        static let step = Font.title3
        static let head = Font.headline
        static let text = Font.body
        static let small = Font.callout
        static let note = Font.subheadline
        static let fine = Font.footnote
        #endif
    }

    /// Lines of text stop growing here on an iPad or a Mac.
    static let columnWidth: CGFloat = 640

    /// Everything that moves uses these: critically damped, so nothing bounces
    /// that was not thrown.
    enum Motion {
        static let move = Animation.spring(response: 0.6, dampingFraction: 1)
        static let settle = Animation.spring(response: 0.42, dampingFraction: 1)
        /// The lantern coming on. The one slow thing in the app.
        static let light = Animation.spring(response: 1.1, dampingFraction: 1)
    }
}

extension View {
    /// The big line at the top of a screen.
    func titleStyle() -> some View {
        font(Theme.Face.title.weight(.semibold)).tracking(-0.9).foregroundStyle(Theme.ink)
    }

    /// Keep text in a readable column, centred when the window is wider.
    func readableColumn(_ width: CGFloat = Theme.columnWidth) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }

    /// The page behind a screen.
    func ground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    /// Solid ground behind buttons pinned to the bottom, fading in above them,
    /// so text scrolling past never shows through.
    func groundedBar() -> some View {
        frame(maxWidth: .infinity)
            .background {
                VStack(spacing: 0) {
                    LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                    Theme.background
                }
                .padding(.top, -28)
                .ignoresSafeArea()
            }
    }

    /// Clear glass for a floating control, or a plain material where the
    /// system has no Liquid Glass (macOS 15).
    @ViewBuilder
    func controlGlass(_ shape: some Shape) -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Theme.hairline, lineWidth: 0.5))
        }
    }
}

extension Int64 {
    /// "0.70 GB", "695 MB".
    var byteText: String {
        let (number, unit) = byteParts
        return "\(number) \(unit)"
    }

    /// The number and its unit apart, for a big reading with a small unit.
    var byteParts: (number: String, unit: String) {
        let gb = Double(self) / Double(1 << 30)
        if gb >= 10 { return (String(format: "%.0f", gb), "GB") }
        if gb >= 1 { return (String(format: "%.2f", gb), "GB") }
        return (String(format: "%.0f", Double(self) / Double(1 << 20)), "MB")
    }
}
