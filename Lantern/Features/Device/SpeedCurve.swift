import SwiftUI

/// Writing speed through the last reply: one warm line and the light under it.
struct SpeedCurve: View {
    let values: [Double]

    var body: some View {
        ZStack {
            CurveShape(values: values, closed: true)
                .fill(LinearGradient(colors: [Theme.flame.opacity(0.42), Theme.flame.opacity(0)], startPoint: .top, endPoint: .bottom))
            CurveShape(values: values, closed: false)
                .stroke(Theme.flame, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityElement()
        .accessibilityLabel("Writing speed over the last reply")
        .accessibilityValue(values.isEmpty ? "No reply yet" : "From \(Int(values.min() ?? 0)) to \(Int(values.max() ?? 0)) tokens a second")
    }
}

/// A smooth line through evenly spaced values, scaled to its own tallest one.
nonisolated private struct CurveShape: Shape {
    let values: [Double]
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        guard values.count > 1, let top = values.max(), top > 0 else { return Path() }
        let room = rect.insetBy(dx: 0, dy: 3)
        let points = values.enumerated().map { index, value in
            CGPoint(x: room.minX + room.width * Double(index) / Double(values.count - 1),
                    y: room.maxY - room.height * 0.92 * max(0, value) / top)
        }
        var path = Path()
        path.move(to: points[0])
        for (from, to) in zip(points, points.dropFirst()) {
            let middle = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
