import SwiftUI

/// Overlapping initials. Colours follow the order of `names`.
struct PersonChips: View {
    private let names: [String]

    init(names: [String]) {
        self.names = names
    }

    var body: some View {
        FlowLayout(spacing: -Space.s * 0.75, rowSpacing: Space.xs) {
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                PersonChip(name: name, index: index)
                    // A ring that separates each initial from the one it overlaps.
                    .background(Circle().fill(Palette.card).padding(-2))
            }
        }
        .padding(2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names.joined(separator: ", "))
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PersonChips(names: ["Sam", "Alex", "Mia", "Leo"])
    }
}
#endif
