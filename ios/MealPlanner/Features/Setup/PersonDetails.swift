import SwiftUI

/// What opens from someone's place: their name, age, allergies and what they won't eat. "Done" is
/// the way out. Every change goes to the model by their id, so it can reach nobody else.
struct PersonDetails: View {
    private static let allergyNote =
        "Fish includes shellfish, and nuts includes peanuts. We can't check for any other allergy yet."

    private let model: SetupModel
    private let id: DraftPerson.ID
    private let isCard: Bool
    @State private var isAskingToRemove = false
    @FocusState private var isNameFocused: Bool
    @FocusState private var isDislikesFocused: Bool
    /// How wide each field's prompt is. It grows with the text.
    @ScaledMetric(relativeTo: .body) private var namePrompt: CGFloat = 142
    @ScaledMetric(relativeTo: .subheadline) private var dislikesPrompt: CGFloat = 184

    init(model: SetupModel, id: DraftPerson.ID, isCard: Bool = false) {
        self.model = model
        self.id = id
        self.isCard = isCard
    }

    var body: some View {
        if let person = model.person(id) {
            VStack(alignment: .leading, spacing: 0) {
                if model.isStarting { welcome }
                VStack(alignment: .leading, spacing: Space.l) {
                    name(of: person)
                    age(of: person)
                    allergies
                    food(of: person)
                }
                Spacer(minLength: Space.xl)
                footer(for: person)
            }
        }
    }

    /// The first thing anyone setting up sees.
    private var welcome: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ScreenTitle("Let's set up your family", font: isCard ? .largeTitleRubik : .setupTitleRubik)
            StepHint("About two minutes. Start with yourself. You can change anything later.")
        }
        .padding(.bottom, Space.l)
    }

    // MARK: Questions

    private func name(of person: DraftPerson) -> some View {
        FieldAndChip(isFieldFirst: true, leastField: namePrompt + 2 * Space.l) {
            FieldCard("Name or nickname", text: typed(\.name), label: "Name", isFocused: $isNameFocused)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
            // Never a child.
            if person.age == .a {
                ChoiceChip("This is me", isOn: Binding(
                    get: { model.person(id)?.isMe ?? false },
                    set: { isMe in model.whileOpen(id) { model.setMe(isMe, for: id) } }
                ), tone: .plain, isBesideField: true)
            }
        }
    }

    private func age(of person: DraftPerson) -> some View {
        question("Age") {
            FlowLayout {
                ForEach(AgeBand.allCases, id: \.self) { age in
                    // One is always chosen. Tapping that one leaves it so.
                    ChoiceChip(age.short, isOn: Binding(
                        get: { model.person(id)?.age == age },
                        set: { _ in choose { $0.age = age } }
                    ), tone: .plain)
                }
            }
        }
    }

    private var allergies: some View {
        question("Allergies") {
            FlowLayout {
                ForEach(Allergen.allCases, id: \.self) { allergen in
                    // Read from the model each time, so that it never shows or changes an old tick.
                    ChoiceChip(allergen.label, isOn: Binding(
                        get: { model.person(id)?.allergies.contains(allergen) ?? false },
                        set: { isOn in
                            choose {
                                if isOn { $0.allergies.insert(allergen) } else { $0.allergies.remove(allergen) }
                            }
                        }
                    ), tone: .allergy)
                }
            }
            Text(Self.allergyNote)
                .font(.calloutText)
                .foregroundStyle(Palette.mute)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func food(of person: DraftPerson) -> some View {
        question("Food") {
            FieldAndChip(isFieldFirst: false, leastField: dislikesPrompt + 2 * Space.m) {
                ChoiceChip("Vegetarian", isOn: Binding(
                    get: { model.person(id)?.vegetarian ?? false },
                    set: { isOn in choose { $0.vegetarian = isOn } }
                ), tone: .plain)
                FieldCard(
                    "Won't eat, e.g. mushrooms", text: typed(\.dislikes), label: "Won't eat",
                    isBesideChip: true, isFocused: $isDislikesFocused
                )
                .submitLabel(.done)
            }
        }
    }

    private func question(_ title: String, @ViewBuilder answers: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title)
                .font(.calloutText.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            answers()
        }
    }

    /// What they typed, as it is now in the model. It gets there even once they have been closed: as a
    /// field lets go, iOS can still put its last word right.
    private func typed(_ answer: WritableKeyPath<DraftPerson, String>) -> Binding<String> {
        Binding(
            get: { (model.person(id) ?? DraftPerson())[keyPath: answer] },
            set: { new in model.edit(id) { $0[keyPath: answer] = new } }
        )
    }

    /// Changes one of their other answers, which only counts while they are open.
    private func choose(_ change: (inout DraftPerson) -> Void) {
        model.whileOpen(id) { model.edit(id, change) }
    }

    // MARK: The way out

    private func footer(for person: DraftPerson) -> some View {
        let name = person.trimmedName.isEmpty ? "this person" : person.trimmedName
        return VStack(spacing: Space.xs) {
            PrimaryButton("Done", isEnabled: model.canClosePerson && !model.isLocked) {
                putKeyboardAway()
                model.closePerson()
            }
            if model.canRemove(id) {
                TextLink("Remove \(name)", isDestructive: true) {
                    model.whileOpen(id) {
                        // Before anything is asked, or the keyboard would come back after it.
                        putKeyboardAway()
                        if model.removalNeedsAsking(id) { isAskingToRemove = true } else { model.removePerson(id) }
                    }
                }
                // Not a `confirmationDialog`, which has no Cancel to see: it points at the link instead.
                .alert("Remove \(name)?", isPresented: $isAskingToRemove) {
                    Button("Remove", role: .destructive) { model.whileOpen(id) { model.removePerson(id) } }
                    Button("Cancel", role: .cancel) {}
                }
            }
        }
    }

    private func putKeyboardAway() {
        isNameFocused = false
        isDislikesFocused = false
    }
}

/// A field with a chip on its line, or each on a line of its own when that would leave the field too
/// narrow for its prompt. One layout for both, so that changing over rebuilds neither.
private struct FieldAndChip: Layout {
    let isFieldFirst: Bool
    /// The narrowest the field can be with its whole prompt showing.
    let leastField: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: frames(across: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(across: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func frames(across width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        func frame(_ subview: LayoutSubview, width: CGFloat) -> CGRect {
            let height = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            return CGRect(x: 0, y: 0, width: width, height: height)
        }
        // The chip is not always there.
        guard subviews.count == 2 else { return subviews.map { frame($0, width: width) } }

        let chip = isFieldFirst ? 1 : 0
        let chipWidth = min(subviews[chip].sizeThatFits(.unspecified).width, width)
        let left = width - chipWidth - Space.s
        let isOneLine = left >= leastField
        var frames = subviews.indices.map {
            frame(subviews[$0], width: $0 == chip ? chipWidth : isOneLine ? left : width)
        }
        if isOneLine {
            let height = max(frames[0].height, frames[1].height)
            frames[1].origin.x = frames[0].width + Space.s
            for index in frames.indices { frames[index].origin.y = (height - frames[index].height) / 2 }
        } else {
            frames[1].origin.y = frames[0].height + Space.s
        }
        return frames
    }
}

#if DEBUG
#Preview {
    if let app = offlineModel(arguments: ["-signedIn", "setup", "-setupDraft", "four"]) {
        let model = SetupModel(app: app)
        ScrollView {
            PersonDetails(model: model, id: model.draft.people[2].id)
                .padding(20)
        }
        .background(Palette.background)
    }
}
#endif
