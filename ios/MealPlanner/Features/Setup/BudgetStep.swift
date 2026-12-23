import SwiftUI

/// The sixth step's words: the week's budget, which starts at what families like this one spend.
struct BudgetStep: View {
    let model: SetupModel

    var body: some View {
        SetupQuestion("What's your food budget for the week?", model: model) {
            VStack(spacing: Space.l) {
                NumberStepper(
                    value: Binding(
                        get: { model.draft.budget ?? model.suggestedBudget },
                        set: { model.draft.budget = $0 }
                    ),
                    range: SetupModel.budgetRange,
                    step: 5,
                    label: "Weekly food budget",
                    style: .large
                ) { "£\($0)" }
                StepHint(
                    "Just the food in your meal plan. "
                        + "Families like yours often spend about £\(model.suggestedBudget) on that."
                )
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
