import SwiftUI

/// What the label under someone says: "Gluten, dairy, egg". Nil is for allergies that could not all be
/// read, which must never pass for none.
func allergyLabel(_ allergies: [Allergen]?) -> String {
    guard let allergies else { return "Allergies not read" }
    return allergies.isEmpty ? "No allergies" : sentence(allergies.map(\.label))
}

/// Who someone is: "You, teen or adult", "Age 4 to 6, vegetarian".
func aboutLine(_ member: MemberSummary, isMe: Bool) -> String {
    sentence([isMe ? "You" : nil, member.age.short, member.isVegetarian ? "Vegetarian" : nil].compactMap { $0 })
}

/// Everything about a person, for VoiceOver: "Leo, age 4 to 6, allergies: nuts". Names every allergy.
func placeDescription(_ member: MemberSummary, isMe: Bool) -> String {
    let allergies = allergyLabel(member.allergies).lowercased()
    let hasAllergies = member.allergies?.isEmpty == false
    return [
        member.name, aboutLine(member, isMe: isMe).lowercased(), hasAllergies ? "allergies: \(allergies)" : allergies,
    ].joined(separator: ", ")
}

/// With commas, and one capital at the start.
private func sentence(_ parts: [String]) -> String {
    let words = parts.joined(separator: ", ").lowercased()
    return words.prefix(1).uppercased() + words.dropFirst()
}

private extension SetupPlace.Tag {
    /// Every allergy by name.
    init(_ member: MemberSummary) {
        self.init(text: allergyLabel(member.allergies), isAllergy: member.allergies?.isEmpty == false)
    }

    /// Each word on a line of its own.
    var words: Self { Self(text: text.replacing(" ", with: "\n"), isAllergy: isAllergy) }
}

private extension SetupPlace.Lettering {
    /// Of who someone is, under their name.
    var aboutFont: Font { self == .large ? .system(.callout, weight: .medium) : .calloutText }
}

/// One person's place on the Family tab: setup's, with who they are and every allergy under the name,
/// all on as many lines as they take. There is nothing to tap.
struct FamilyPlace: View {
    let member: MemberSummary
    let index: Int
    let isMe: Bool
    let size: SetupPlace.Size

    var body: some View {
        NamedPlate(
            PlateDisc(name: member.name, index: index, diameter: size.plate), name: member.name,
            lettering: size.lettering
        ) {
            Text(aboutLine(member, isMe: isMe))
                .font(size.lettering.aboutFont)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            TagLabel(tag: .init(member), font: size.lettering.tagFont)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(placeDescription(member, isMe: isMe))
        .accessibilityAddTraits(.isStaticText)
        .accessibilitySortPriority(ReadingOrder.place(index))
    }

    /// As wide as the widest word in any of these places. A place narrower than that would break it.
    struct WidestWord: View {
        let people: [MemberSummary]
        let myMemberID: MemberSummary.ID?
        let lettering: SetupPlace.Lettering

        var body: some View {
            VStack {
                column(of: people.map(\.name))
                    .font(lettering.nameFont)
                column(of: people.map { aboutLine($0, isMe: $0.id == myMemberID) })
                    .font(lettering.aboutFont)
                ForEach(people) { TagLabel(tag: SetupPlace.Tag($0).words, font: lettering.tagFont) }
            }
            .fixedSize()
            // As in setup, where a hair less than a word needs breaks it.
            .padding(.trailing, 1)
        }

        private func column(of lines: [String]) -> Text {
            Text(lines.flatMap { $0.split(separator: " ") }.joined(separator: "\n"))
        }
    }
}

/// One person in the list, for when a word is too wide for a place at the table or the text is large.
struct FamilyRow: View, Identifiable {
    let member: MemberSummary
    let index: Int
    let isMe: Bool

    nonisolated var id: MemberSummary.ID { member.id }

    var body: some View {
        // The allergies go under the rest when there is no room beside it, and all of it goes under the
        // plate when a word is too wide to be beside that. So no word is ever broken that fits on a line.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.m) {
                chip
                who.fixedSize()
                Spacer(minLength: Space.s)
                allergies.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    chip
                    VStack(alignment: .leading, spacing: Space.xs) {
                        who
                        allergies
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    // It asks for no width itself, so that only the widest word decides.
                    .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: Space.m) {
                    chip
                    widestWord
                }
                .frame(height: 0)
                .hidden()
            }
            VStack(alignment: .leading, spacing: Space.xs) {
                chip
                who
                allergiesFromTheEdge
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(placeDescription(member, isMe: isMe))
        .accessibilityAddTraits(.isStaticText)
    }

    private var chip: some View { PersonChip(name: member.name, index: index, diameter: 38) }

    private var who: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s) { nameAndYou }
                VStack(alignment: .leading, spacing: Space.xs) { nameAndYou }
            }
            // "You" is beside the name.
            Text(aboutLine(member, isMe: false))
                .font(.noteText)
                .foregroundStyle(Palette.mute)
        }
    }

    @ViewBuilder
    private var nameAndYou: some View {
        Text(member.name)
            .font(.titleRubik)
            .foregroundStyle(Palette.ink)
        if isMe {
            Text("You")
                .font(.captionText)
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, Space.s)
                .padding(.vertical, Space.xs)
                .background(Palette.soft, in: .rect(cornerRadius: Radius.chip))
        }
    }

    private var tag: SetupPlace.Tag { SetupPlace.Tag(member) }

    private var allergies: some View { allergies(tag) }

    private func allergies(_ tag: SetupPlace.Tag) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            if tag.isAllergy { warning }
            Text(tag.text)
        }
        .modifier(AllergyLettering(member: member))
    }

    /// With the sign as part of the words, so that they go on under it with all the width there is.
    private var allergiesFromTheEdge: some View {
        (tag.isAllergy ? Text("\(warning) \(tag.text)") : Text(tag.text))
            .modifier(AllergyLettering(member: member))
    }

    private var warning: Image { Image(systemName: "exclamationmark.triangle.fill") }

    /// As wide as the widest word there is beside the plate.
    private var widestWord: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(member.name.replacing(" ", with: "\n"))
                .font(.titleRubik)
            Text(aboutLine(member, isMe: false).replacing(" ", with: "\n"))
                .font(.noteText)
            allergies(tag.words)
        }
        .fixedSize()
        // A hair less than a word needs breaks it.
        .padding(.trailing, 1)
    }
}

/// None is quiet. Any allergy, and any that could not be read, stands out.
private struct AllergyLettering: ViewModifier {
    let member: MemberSummary

    func body(content: Content) -> some View {
        let isNone = member.allergies?.isEmpty == true
        let isAllergy = member.allergies?.isEmpty == false
        content
            .font(.bodyText.weight(isNone ? .regular : .semibold))
            .foregroundStyle(isAllergy ? Palette.danger : isNone ? Palette.mute : Palette.ink)
    }
}

#if DEBUG
#Preview {
    let size = SetupPlace.Size(plate: 84, dish: 150)
    let sam = MemberSummary(id: UUID(), name: "Sam", age: .a, position: 0, allergies: [], isVegetarian: true)
    let leo = MemberSummary(
        id: UUID(), name: "Leo", age: .y, position: 1, allergies: Allergen.allCases, isVegetarian: false
    )
    let mia = MemberSummary(id: UUID(), name: "Mia", age: .t, position: 2, allergies: nil, isVegetarian: false)
    PreviewPair {
        HStack(alignment: .top) {
            FamilyPlace(member: sam, index: 0, isMe: true, size: size)
            FamilyPlace(member: leo, index: 1, isMe: false, size: size)
            FamilyPlace(member: mia, index: 2, isMe: false, size: size)
        }
        FamilyRow(member: sam, index: 0, isMe: true)
        FamilyRow(member: leo, index: 1, isMe: false)
        FamilyRow(member: mia, index: 2, isMe: false)
    }
}
#endif
