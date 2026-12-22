import SwiftUI

/// Overlapping initials, each in that person's own colour.
struct PersonChips: View {
    private let people: [FamilyPerson]

    init(people: [FamilyPerson]) {
        self.people = people
    }

    /// The chips to draw, in the order given.
    var chips: [PersonChip] {
        people.map { PersonChip(name: $0.name, index: $0.index) }
    }

    var body: some View {
        FlowLayout(spacing: -Space.s * 0.75, rowSpacing: Space.xs) {
            // Identified by position, so that two equal entries still draw two chips.
            ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                chip
                    // A ring that separates each initial from the one it overlaps.
                    .background(Circle().fill(Palette.card).padding(-2))
            }
        }
        .padding(2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(people.map(\.name).joined(separator: ", "))
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PersonChips(people: [FamilyPerson(name: "Mia", index: 2), FamilyPerson(name: "Leo", index: 3)])
    }
}
#endif
