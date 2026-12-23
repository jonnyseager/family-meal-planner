import SwiftUI

/// The fourth step's words: a number for each person.
struct SnacksStep: View {
    let model: SetupModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SetupQuestion("How many snacks a day?", model: model) {
            // As in the lists of the other steps, the largest text has the whole width.
            if typeSize.isAccessibilitySize {
                rows
            } else {
                rows
                    .padding(.horizontal, Space.l)
                    .background(Palette.card, in: .rect(cornerRadius: Radius.card))
            }
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(model.draft.people.enumerated()), id: \.element.id) { index, person in
                if index > 0 || typeSize.isAccessibilitySize {
                    Rectangle()
                        .fill(Palette.line)
                        .frame(height: 1)
                }
                let name = SetupPlace.name(of: person)
                NumberStepper(
                    value: Binding(
                        get: { model.person(person.id)?.snacks ?? 0 },
                        set: { snacks in model.edit(person.id) { $0.snacks = snacks } }
                    ),
                    range: SetupModel.snackRange,
                    label: name,
                    spokenLabel: "Snacks a day for \(name)",
                    person: FamilyPerson(name: person.trimmedName, index: index)
                )
                .padding(.vertical, typeSize.isAccessibilitySize ? Space.m : 9)
            }
        }
    }
}
