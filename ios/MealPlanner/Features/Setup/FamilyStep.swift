import SwiftUI

/// The first step's words. People are places on the table, or a list here when they have no room there.
struct FamilyStep: View {
    let model: SetupModel
    let isList: Bool
    let isCard: Bool

    private static let howLong = "About two minutes. You can change anything later."

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle("Let's set up your family", font: isCard ? .largeTitleRubik : .setupTitleRubik)
            StepHint(isList ? Self.howLong : "Give everyone who eats at home a place. Tap a place to change it.")
                .padding(.top, Space.s)
            if isList {
                list
                    .padding(.top, Space.l)
            }
            // A card has no foot to push its button to, so it is given the height it is drawn with.
            Spacer(minLength: isCard && !isList ? 2 * Space.xxl : Space.xl)
            footer
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(model.draft.people.enumerated()), id: \.element.id) { index, person in
                Rectangle()
                    .fill(Palette.line)
                    .frame(height: 1)
                Button {
                    model.openPerson(person.id)
                } label: {
                    PersonRow(person: person, index: index)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(placeDescription(person))
            }
        }
    }

    private var footer: some View {
        VStack(spacing: Space.m) {
            // What stops the button, above it, or else how long this takes.
            if let note = model.continueHint ?? (isList ? nil : Self.howLong) {
                Text(note)
                    .font(.calloutText)
                    .foregroundStyle(Palette.mute)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            if isList {
                PrimaryButton("Add a person", isOutlined: true, isEnabled: !model.isLocked) { model.addPerson() }
            }
            PrimaryButton("That's everyone", isEnabled: model.canContinue && !model.isLocked) { model.next() }
        }
    }
}

/// What a step's title goes on to say.
struct StepHint: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.bodyText)
            .foregroundStyle(Palette.mute)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Someone in the list: their initial, their name and every allergy.
private struct PersonRow: View {
    let person: DraftPerson
    let index: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.l) {
            PersonChip(name: person.trimmedName, index: index)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(SetupPlace.name(of: person))
                    .font(.figure)
                    .foregroundStyle(Palette.ink)
                if !person.allergies.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(allergySummary(person.allergies))
                    }
                    .font(.bodyText.weight(.semibold))
                    .foregroundStyle(Palette.danger)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(.rect)
    }
}
