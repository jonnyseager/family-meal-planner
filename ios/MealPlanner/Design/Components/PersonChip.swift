import SwiftUI

/// A person's initial on their own colour. `index` is their place in the family.
struct PersonChip: View {
    private let name: String
    private let index: Int
    @ScaledMetric private var diameter: CGFloat = 28

    init(name: String, index: Int) {
        self.name = name
        self.index = index
    }

    /// Which of the person colours this chip uses. Wraps after the last one.
    var colourIndex: Int {
        let count = Palette.people.count
        return (index % count + count) % count
    }

    var body: some View {
        // Grows with Dynamic Type, but not so far that a family fills the screen.
        let size = min(diameter, 56)
        Text(name.prefix(1).uppercased())
            .font(.custom("Rubik", fixedSize: size * 0.47).weight(.semibold))
            .foregroundStyle(Palette.onPerson(colourIndex))
            .frame(width: size, height: size)
            .background(Palette.people[colourIndex], in: .circle)
            .accessibilityLabel(name)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PersonChip(name: "Sam", index: 0)
        PersonChip(name: "Alex", index: 1)
    }
}
#endif
