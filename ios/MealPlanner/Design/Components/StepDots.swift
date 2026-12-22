import SwiftUI

/// Progress through a set of steps. `current` counts from 1.
struct StepDots: View {
    private let count: Int
    private let current: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(count: Int, current: Int) {
        self.count = count
        self.current = current
    }

    var body: some View {
        HStack(spacing: Space.s) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current - 1 ? Palette.brand : Palette.track)
                    .frame(width: index == current - 1 ? Space.xl : Space.s, height: Space.s)
            }
        }
        .animation(Motion.spring(reduceMotion), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current) of \(count)")
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        StepDots(count: 5, current: 2)
    }
}
#endif
