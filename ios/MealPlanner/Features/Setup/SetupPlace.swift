import SwiftUI

/// The label under a name: nil for none, the one allergy, or how many there are.
func allergyTag(_ allergies: Set<Allergen>) -> String? {
    allergies.count > 1 ? "\(allergies.count) allergies" : allergies.first?.label
}

/// Everything about a person, for VoiceOver: "Leo, age 4 to 6, allergies: nuts". Names every allergy.
func placeDescription(_ person: DraftPerson) -> String {
    describe(person, [person.isMe ? "you" : nil, person.age.short.lowercased()].compactMap { $0 })
}

/// Who someone is and every allergy they have, for VoiceOver: "Leo, allergies: nuts".
func allergyDescription(_ person: DraftPerson) -> String { describe(person, []) }

private func describe(_ person: DraftPerson, _ details: [String]) -> String {
    let name = person.trimmedName.isEmpty ? "Someone with no name yet" : person.trimmedName
    let summary = allergySummary(person.allergies).lowercased()
    return ([name] + details + [person.allergies.isEmpty ? summary : "allergies: \(summary)"])
        .joined(separator: ", ")
}

/// One person's place at the family table: their plate, their name and a label.
struct SetupPlace: View {
    /// How large the words are: `large` is for a table with a card beside or under it.
    enum Lettering: CaseIterable {
        case usual, large

        var nameFont: Font {
            .custom("Rubik", size: self == .large ? 24 : 18, relativeTo: .title).weight(.semibold)
        }

        var tagFont: Font {
            self == .large ? .wideCaptionText : .captionText
        }
    }

    /// How large everyone's places are, and the dish they sit round. The step and the window decide
    /// it, in `SetupRoom.placeSizes`.
    struct Size: Equatable {
        /// Of the coloured circle.
        let plate: CGFloat
        /// Of the dish in the middle.
        let dish: CGFloat
        var lettering = Lettering.usual

        /// Of the plate, rim and all.
        var rim: CGFloat { plate + 2 * PlateDisc.ring }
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
    /// Nil on every step but lunch. There everyone keeps room for "Out", so that nobody's plate
    /// moves when one is cleared.
    var isOut: Bool?

    static func name(of person: DraftPerson) -> String {
        person.trimmedName.isEmpty ? "Add a name" : person.trimmedName
    }

    var body: some View {
        NamedPlate(
            PlateDisc(name: person.name, index: index, diameter: size.plate, isEmpty: isOut ?? false),
            name: isBeingNamed && person.trimmedName.isEmpty ? " " : Self.name(of: person), lettering: size.lettering
        ) {
            if let tag = isOut == nil ? tag : Tag(text: "Out") {
                TagLabel(tag: tag, font: size.lettering.tagFont)
                    .padding(.top, 5)
                    .opacity(isOut == false ? 0 : 1)
            }
        }
    }

    /// As wide as the widest thing in any of these places that has to stay on one line: a word of a
    /// name, or a whole label.
    struct WidestWord: View {
        let people: [DraftPerson]
        let lettering: Lettering

        var body: some View {
            VStack {
                // One word to a line.
                Text(people.flatMap { name(of: $0).split(separator: " ") }.joined(separator: "\n"))
                    .font(lettering.nameFont)
                ForEach(people) { person in
                    if let tag = Tag.family(person) { TagLabel(tag: tag, font: lettering.tagFont) }
                }
            }
            .fixedSize()
            // Text says how wide it is to the nearest pixel, and offered a hair less than it needs
            // it breaks the word.
            .padding(.trailing, 1)
        }
    }
}

/// Someone's plate with their name under it, on any table, and under that whatever else is said of them.
struct NamedPlate<Below: View>: View {
    private let plate: PlateDisc
    private let name: String
    private let lettering: SetupPlace.Lettering
    private let below: Below

    init(_ plate: PlateDisc, name: String, lettering: SetupPlace.Lettering, @ViewBuilder below: () -> Below) {
        self.plate = plate
        self.name = name
        self.lettering = lettering
        self.below = below()
    }

    var body: some View {
        VStack(spacing: 0) {
            plate
            Text(name)
                .font(lettering.nameFont)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                // 15 below the coloured circle.
                .padding(.top, 15 - PlateDisc.ring)
            below
        }
        .frame(maxWidth: .infinity)
    }
}

/// On its own white, as red straight on the cloth is not a checked pair. Setup's are always on one
/// line. The Family tab's go on as many as they need.
struct TagLabel: View {
    let tag: SetupPlace.Tag
    let font: Font

    var body: some View {
        HStack(spacing: Space.xs) {
            if tag.isAllergy { Image(systemName: "exclamationmark.triangle.fill") }
            Text(tag.text)
                .multilineTextAlignment(.center)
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
        if size.lettering == .large { return 116 }
        return isCrowd ? 72 : size.plate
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
                .font(
                    .custom("Rubik", size: size.lettering == .large ? 20 : isCrowd ? 18 : 16, relativeTo: .title)
                        .weight(.semibold)
                )
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview {
    let size = SetupPlace.Size(plate: 84, dish: 150)
    PreviewPair {
        SetupPlace(person: DraftPerson(name: "Sam"), index: 0, tag: .init(text: "You"), size: size)
        SetupPlace(person: DraftPerson(name: "Leo"), index: 2, tag: .init(text: "Nuts", isAllergy: true), size: size)
        SetupPlace(person: DraftPerson(name: "Mia"), index: 3, tag: nil, size: size, isOut: true)
        AddPlace(size: size, isCrowd: false)
    }
}
#endif
