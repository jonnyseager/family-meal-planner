import SwiftUI

/// The last step's words: everyone's allergies in full, to be checked before anything is saved.
struct AllergyCheckStep: View {
    let model: SetupModel
    @Environment(\.dynamicTypeSize) private var typeSize

    /// One for each person, made from the draft as it is now.
    var rows: [AllergyCheckRow] {
        model.draft.people.enumerated().map { AllergyCheckRow(model: model, person: $1, index: $0) }
    }

    var body: some View {
        SetupQuestion(
            "Check everyone's allergies",
            hint: "We plan around these. Always check packaging too. We can't check for any other allergy yet."
        ) {
            VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 0 : Space.m) {
                FamilyRows(rows: rows)
                if typeSize.isAccessibilitySize {
                    // With no card, this is where the rows end.
                    Rectangle()
                        .fill(Palette.line)
                        .frame(height: 1)
                }
                tick
            }
        } foot: {
            VStack(spacing: Space.m) {
                ErrorNote(model.error)
                PrimaryButton(
                    "Plan my week",
                    isEnabled: model.canFinish,
                    progressLabel: model.isSaving ? "Saving" : nil,
                    action: finish
                )
            }
        }
    }

    /// All of the row is one button, and the system switch only what it looks like. As a control of its
    /// own, now and then a touch on it did nothing at all. Why is not known.
    private var tick: some View {
        let words = "I've checked everyone's allergies"
        return Button {
            // A system switch gives one by itself when it is touched.
            Haptics.tap()
            model.allConfirmed.toggle()
        } label: {
            Toggle(isOn: .constant(model.allConfirmed)) {
                Text(words)
                    .font(.bodyText)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.vertical, typeSize.isAccessibilitySize ? Space.m : 0)
            }
            .tint(Palette.brand)
            .allowsHitTesting(false)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        // To VoiceOver it is a switch, not a button with one in it.
        .accessibilityRepresentation {
            Toggle(words, isOn: Binding(get: { model.allConfirmed }, set: { model.allConfirmed = $0 }))
        }
        .disabled(model.isLocked)
    }

    private func finish() {
        Task {
            if await model.finish() {
                // Not when the server kept another family, which is about to be said.
                if !model.hasNotice { Haptics.success() }
            } else {
                announce(model.error)
            }
        }
    }
}

/// Who someone is and every allergy they have, on as many lines as that takes. Opens their details.
struct AllergyCheckRow: View, Identifiable {
    let model: SetupModel
    let person: DraftPerson
    let index: Int

    nonisolated var id: DraftPerson.ID { person.id }
    var name: String { SetupPlace.name(of: person) }
    var allergies: String { allergySummary(person.allergies) }

    var body: some View {
        Button {
            model.openPerson(person.id)
        } label: {
            // Under the name when there is no room beside it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.m) {
                    chip
                    who
                    Spacer(minLength: Space.s)
                    summary
                    arrow
                }
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    chip
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                            who
                                .frame(maxWidth: .infinity, alignment: .leading)
                            arrow
                        }
                        summary
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(model.isLocked)
        .accessibilityLabel(allergyDescription(person))
    }

    private var chip: some View { PersonChip(name: person.trimmedName, index: index, diameter: 38) }

    private var who: some View {
        Text(name)
            .font(.titleRubik)
            .foregroundStyle(Palette.ink)
    }

    private var summary: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            if !person.allergies.isEmpty { Image(systemName: "exclamationmark.triangle.fill") }
            Text(allergies)
        }
        .font(.bodyText.weight(person.allergies.isEmpty ? .regular : .semibold))
        .foregroundStyle(person.allergies.isEmpty ? Palette.mute : Palette.danger)
    }

    private var arrow: some View {
        Image(systemName: "chevron.right")
            .font(.calloutText.weight(.semibold))
            .foregroundStyle(Palette.mute)
    }
}
