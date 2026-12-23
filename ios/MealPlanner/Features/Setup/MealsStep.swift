import SwiftUI

/// A meal a family can eat together, and the dish it is on the table.
enum Meal: CaseIterable {
    case breakfast, lunch, dinner

    var name: String {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        }
    }

    var dish: Dish {
        switch self {
        case .breakfast: .porridge
        case .lunch: .sandwich
        case .dinner: .traybake
        }
    }

    /// Its answer.
    var isTogether: WritableKeyPath<Together, Bool> & Sendable {
        switch self {
        case .breakfast: \.breakfast
        case .lunch: \.lunch
        case .dinner: \.dinner
        }
    }
}

/// The second step's words. The meals are dishes on the table, or chips here in large text.
struct MealsStep: View {
    let model: SetupModel
    let isList: Bool

    var body: some View {
        SetupQuestion(
            "Which meals do you usually eat together?",
            hint: "We'll plan one dish for everyone at these. Other meals get planned person by person.",
            model: model
        ) {
            if isList {
                FlowLayout {
                    ForEach(Meal.allCases, id: \.self) { meal in
                        ChoiceChip(meal.name, isOn: Binding(
                            get: { model.draft.together[keyPath: meal.isTogether] },
                            set: { model.draft.together[keyPath: meal.isTogether] = $0 }
                        ), tone: .plain)
                    }
                }
            }
        }
    }
}
