import SwiftUI

/// The line follows the preset's ten band gains at the current intensity.
struct ProfileCurve: View {
    let gains: [Float]

    var body: some View {
        Canvas { context, size in
            guard !gains.isEmpty else { return }
            let mid = size.height / 2
            let step = size.width / CGFloat(gains.count)
            let grid = Path { path in
                for index in gains.indices {
                    let x = step * (CGFloat(index) + 0.5)
                    path.move(to: CGPoint(x: x, y: 1))
                    path.addLine(to: CGPoint(x: x, y: size.height - 1))
                }
            }
            context.stroke(grid, with: .color(.secondary.opacity(0.18)), lineWidth: 1)
            let center = Path { path in
                path.move(to: CGPoint(x: 0, y: mid))
                path.addLine(to: CGPoint(x: size.width, y: mid))
            }
            context.stroke(center, with: .color(.secondary.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            let curve = Path { path in
                for (index, gain) in gains.enumerated() {
                    let point = CGPoint(x: step * (CGFloat(index) + 0.5),
                                        y: mid - CGFloat(gain / SoundProfile.gainLimits.upperBound) * (mid - 3))
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            context.stroke(curve, with: .color(.accentColor),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 34)
        .accessibilityHidden(true)
    }
}
