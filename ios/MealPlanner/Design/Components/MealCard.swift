import SwiftUI

/// A meal with its photo and who is eating it.
struct MealCard: View {
    enum Style {
        case tile, hero
    }

    private let style: Style
    private let title: String
    private let meal: String
    private let people: [FamilyPerson]
    private let imageURL: URL?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(style: Style, title: String, meal: String, people: [FamilyPerson], imageURL: URL?) {
        self.style = style
        self.title = title
        self.meal = meal
        self.people = people
        self.imageURL = imageURL
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            photo
            details
                .padding(Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Lets cards side by side share a height.
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.card)
        .clipShape(.rect(cornerRadius: style == .hero ? Radius.hero : Radius.card))
        .shadow(
            color: colorScheme == .dark ? Palette.background : Palette.ink.opacity(0.08),
            radius: Space.m,
            y: Space.xs
        )
        .accessibilityElement(children: .combine)
    }

    private var photo: some View {
        Palette.soft
            .frame(height: style == .hero ? 132 : 104)
            .overlay {
                if let imageURL {
                    AsyncImage(url: imageURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var details: some View {
        // The hero puts the initials beside the title when there is room.
        if style == .hero && !dynamicTypeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: Space.m) {
                words.frame(maxWidth: .infinity, alignment: .leading)
                eaters.fixedSize()
            }
        } else {
            VStack(alignment: .leading, spacing: Space.s) {
                words
                eaters
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(meal)
                .font(.captionText)
                .textCase(.uppercase)
                .kerning(0.7)
                .foregroundStyle(Palette.accentText)
            Text(title)
                .font(style == .hero ? .titleRubik : .headlineRubik)
                .foregroundStyle(Palette.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var eaters: some View {
        PersonChips(people: people)
            .accessibilityLabel("Eating: \(people.map(\.name).joined(separator: ", "))")
    }
}

#if DEBUG
#Preview {
    let family = ["Sam", "Alex", "Mia", "Leo"].enumerated().map { FamilyPerson(name: $1, index: $0) }
    PreviewPair {
        MealCard(style: .tile, title: "Cheese sandwich and an apple", meal: "Lunch", people: [family[2], family[3]], imageURL: nil)
        MealCard(style: .hero, title: "Chicken and veg traybake", meal: "Dinner", people: family, imageURL: nil)
    }
}
#endif
