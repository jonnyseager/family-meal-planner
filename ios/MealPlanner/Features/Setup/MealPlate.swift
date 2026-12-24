import SwiftUI

/// A dish on family setup's table. As a meal to choose it has a name under it, and a ring and a tick
/// once it is chosen.
struct MealPlate: View {
    /// How far the ring goes past the dish, all round.
    nonisolated static let ring: CGFloat = 5

    let dish: Dish
    let diameter: CGFloat
    /// Nil for a dish that is only there to look at.
    let name: String?
    /// Nil when there is nothing to choose.
    let isChosen: Bool?
    let lettering: SetupPlace.Lettering
    /// For its name, and to tap. Nil to be as wide as the dish.
    var width: CGFloat?

    /// A little larger than people's names on an iPhone, as drawn.
    static func nameFont(_ lettering: SetupPlace.Lettering) -> Font {
        .custom("Rubik", size: nameSize(lettering), relativeTo: .title).weight(.semibold)
    }

    nonisolated private static func nameSize(_ lettering: SetupPlace.Lettering) -> CGFloat {
        lettering == .large ? 24 : 19
    }

    /// How tall a name's line is in the usual text size. A line of Rubik is 1.185 of its size.
    nonisolated static func nameHeight(_ lettering: SetupPlace.Lettering) -> CGFloat { nameSize(lettering) * 1.185 }

    /// Closer under a dish that is smaller than drawn, to stay clear of the one below.
    nonisolated static func nameGap(diameter: CGFloat) -> CGFloat { min(Space.m, diameter * 0.08) }

    var body: some View {
        VStack(spacing: 0) {
            DishPicture(dish: dish, diameter: diameter)
                .opacity(isChosen == false ? 0.5 : 1)
                .overlay {
                    if isChosen == true { mark }
                }
            if let name {
                Text(name)
                    .font(Self.nameFont(lettering))
                    .foregroundStyle(Palette.ink)
                    .fixedSize()
                    .padding(.top, Self.nameGap(diameter: diameter))
            }
        }
        .frame(width: width)
    }

    private var mark: some View {
        Circle()
            .strokeBorder(Palette.brand, lineWidth: Self.ring)
            .padding(-Self.ring)
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.onBrand)
                    .frame(width: 30, height: 30)
                    .background(Palette.brand, in: .circle)
                    .padding(3)
                    .background(Palette.plateRing, in: .circle)
                    // On the ring, up to the right.
                    .offset(x: diameter / 2 * 0.73, y: -diameter / 2 * 0.81)
            }
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        MealPlate(dish: .traybake, diameter: 206, name: "Dinner", isChosen: true, lettering: .usual)
        MealPlate(dish: .porridge, diameter: 142, name: "Breakfast", isChosen: false, lettering: .usual)
    }
}
#endif
