import SwiftUI

// Three fader tracks with knobs at different heights.
struct Logo: View {
    var size: CGFloat
    var body: some View {
        let w = size * 0.09
        Path { p in
            for (x, y) in [(0.2, 0.3), (0.5, 0.65), (0.8, 0.4)] {
                p.move(to: CGPoint(x: size * x, y: 0)); p.addLine(to: CGPoint(x: size * x, y: size))
                p.addEllipse(in: CGRect(x: size * x - size * 0.1, y: size * y - size * 0.1, width: size * 0.2, height: size * 0.2))
            }
        }
        .stroke(style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
        .frame(width: size, height: size)
    }
}
