import SwiftUI

/// The third step's words. People are places on the table, or chips here when they have no room there.
struct LunchStep: View {
    let model: SetupModel
    let isList: Bool

    /// What VoiceOver adds to the name of someone who is out.
    static let out = "Out at lunchtime"
    private static let whoIsOut =
        "School dinners, packed lunches you don't make, work canteen. We won't plan those."

    var body: some View {
        SetupQuestion(
            "On school and work days, who's out at lunchtime?",
            // Chips have no place to tap.
            hint: isList ? Self.whoIsOut : "Tap a place to clear it. \(Self.whoIsOut)",
            model: model
        ) {
            if isList {
                FlowLayout {
                    ForEach(model.draft.people) { person in
                        ChoiceChip(SetupPlace.name(of: person), isOn: Binding(
                            get: { model.person(person.id)?.lunchAway ?? false },
                            set: { isOut in model.edit(person.id) { $0.lunchAway = isOut } }
                        ), tone: .plain)
                        .accessibilityValue(person.lunchAway ? Self.out : "")
                    }
                }
            }
        }
    }
}
