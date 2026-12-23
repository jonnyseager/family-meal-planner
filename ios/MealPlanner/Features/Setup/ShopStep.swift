import SwiftUI

/// The fifth step's words: the supermarkets.
struct ShopStep: View {
    let model: SetupModel

    var body: some View {
        SetupQuestion(
            "Where do you usually do your big shop?",
            hint: "We're working on matching prices to your supermarket. "
                + "For now we use typical UK prices you can change.",
            model: model
        ) {
            FlowLayout {
                ForEach(shops, id: \.self) { shop in
                    // Once one is chosen, one always is. Tapping that one leaves it so.
                    ChoiceChip(shop, isOn: Binding(
                        get: { model.draft.shop == shop },
                        set: { _ in model.draft.shop = shop }
                    ), tone: .plain)
                }
            }
        }
    }
}
