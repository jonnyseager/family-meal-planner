import SwiftUI

/// The fourth step's words: a number for each person.
struct SnacksStep: View {
    let model: SetupModel

    var body: some View {
        SetupQuestion("How many snacks a day?", model: model) {
            FamilyRows(rows: model.draft.people.enumerated().map { SnacksRow(model: model, person: $1, index: $0) })
        }
    }
}

private struct SnacksRow: View, Identifiable {
    let model: SetupModel
    let person: DraftPerson
    let index: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    nonisolated var id: DraftPerson.ID { person.id }

    var body: some View {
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
