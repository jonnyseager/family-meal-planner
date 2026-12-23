import SwiftUI

/// The label under a name: nil for none, the one allergy, or how many there are.
func allergyTag(_ allergies: Set<Allergen>) -> String? {
    allergies.count > 1 ? "\(allergies.count) allergies" : allergies.first?.label
}

/// Everything about a person, for VoiceOver: "Leo, age 4 to 6, allergies: nuts". Names every allergy.
func placeDescription(_ person: DraftPerson) -> String {
    let name = person.trimmedName.isEmpty ? "Someone with no name yet" : person.trimmedName
    let summary = allergySummary(person.allergies).lowercased()
    return [
        name,
        person.isMe ? "you" : nil,
        person.age.short.lowercased(),
        person.allergies.isEmpty ? summary : "allergies: \(summary)",
    ]
    .compactMap { $0 }
    .joined(separator: ", ")
}

/// One person's place at the family table: their plate, their name and a label.
struct SetupPlace: View {
    enum Size {
        case small, phone, card

        /// Of the coloured circle.
        var plate: CGFloat {
            switch self {
            case .small: 68
            case .phone: 84
            case .card: 128
            }
        }

        /// Of the plate, rim and all.
        var rim: CGFloat { plate + 2 * PlateDisc.ring }

        var dish: CGFloat {
            switch self {
            case .small: 128
            case .phone: 150
            case .card: 250
            }
        }

        fileprivate var nameFont: Font {
            .custom("Rubik", size: self == .card ? 24 : 18, relativeTo: .title).weight(.semibold)
        }

        fileprivate var tagFont: Font {
            self == .card ? .wideCaptionText : .captionText
        }
    }

    /// A label under the name.
    struct Tag: Equatable {
        let text: String
        var isAllergy = false

        /// On the family step: an allergy takes the place of "You".
        static func family(_ person: DraftPerson) -> Tag? {
            if let allergy = allergyTag(person.allergies) { return Tag(text: allergy, isAllergy: true) }
            return person.isMe ? Tag(text: "You") : nil
        }
    }

    let person: DraftPerson
    let index: Int
    let tag: Tag?
    let size: Size
    /// Their name is being asked for, so with none yet its line is only kept for it.
    var isBeingNamed = false

    static func name(of person: DraftPerson) -> String {
        person.trimmedName.isEmpty ? "Add a name" : person.trimmedName
    }

    var body: some View {
        VStack(spacing: 0) {
            PlateDisc(name: person.name, index: index, diameter: size.plate)
            Text(isBeingNamed && person.trimmedName.isEmpty ? " " : Self.name(of: person))
                .font(size.nameFont)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                // 15 below the coloured circle.
                .padding(.top, 15 - PlateDisc.ring)
            if let tag {
                TagLabel(tag: tag, font: size.tagFont)
                    .padding(.top, 5)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// As wide as the widest thing in any of these places that has to stay on one line: a word of a
    /// name, or a whole label.
    struct WidestWord: View {
        let people: [DraftPerson]
        let size: Size

        var body: some View {
            VStack {
                // One word to a line.
                Text(people.flatMap { name(of: $0).split(separator: " ") }.joined(separator: "\n"))
                    .font(size.nameFont)
                ForEach(people) { person in
                    if let tag = Tag.family(person) { TagLabel(tag: tag, font: size.tagFont) }
                }
            }
            .fixedSize()
            // Text says how wide it is to the nearest pixel, and offered a hair less than it needs
            // it breaks the word.
            .padding(.trailing, 1)
        }
    }
}

/// On its own white, as red straight on the cloth is not a checked pair.
private struct TagLabel: View {
    let tag: SetupPlace.Tag
    let font: Font

    var body: some View {
        HStack(spacing: Space.xs) {
            if tag.isAllergy { Image(systemName: "exclamationmark.triangle.fill") }
            Text(tag.text)
        }
        .font(font)
        .foregroundStyle(tag.isAllergy ? Palette.danger : Palette.ink)
        .padding(.horizontal, Space.s)
        .padding(.vertical, Space.xs)
        .background(Palette.card, in: .rect(cornerRadius: Radius.chip))
    }
}

/// The empty place that adds someone.
struct AddPlace: View {
    let size: SetupPlace.Size
    /// From five, in a seat of its own. Up to four it is under the dish, with room to say more.
    let isCrowd: Bool

    /// Of its outline.
    static func diameter(size: SetupPlace.Size, isCrowd: Bool) -> CGFloat {
        switch size {
        case .small: isCrowd ? 72 : 68
        case .phone: 84
        case .card: 116
        }
    }

    var body: some View {
        let diameter = Self.diameter(size: size, isCrowd: isCrowd)
        VStack(spacing: Space.m) {
            DashedCircle()
                .background(Palette.background.opacity(0.72), in: .circle)
                .overlay {
                    Image(systemName: "plus")
                        .font(.system(size: diameter / 3, weight: .medium))
                        .foregroundStyle(Palette.ink)
                }
                .frame(width: diameter, height: diameter)
            Text(isCrowd ? "Add" : "Add a person")
                .font(.custom("Rubik", size: size == .card ? 20 : isCrowd ? 18 : 16, relativeTo: .title).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        SetupPlace(person: DraftPerson(name: "Sam"), index: 0, tag: .init(text: "You"), size: .phone)
        SetupPlace(person: DraftPerson(name: "Leo"), index: 2, tag: .init(text: "Nuts", isAllergy: true), size: .phone)
        AddPlace(size: .phone, isCrowd: false)
    }
}
#endif
