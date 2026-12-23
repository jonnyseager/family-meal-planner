import SwiftUI

/// The linen cloth and the dishes on it, behind the welcome screens. Decoration only.
struct TableBackdrop: View {
    let table: Table
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Read outside what ignores the safe area: inside, there is none to read.
        GeometryReader { safe in
            GeometryReader { screen in
                let plates = TableLayout.plates(for: table.scene, in: screen.size, clearOf: table.words)
                ZStack(alignment: .topLeading) {
                    cloth(screen.size)
                    dishes(plates, in: screen.size)
                    clockFade(height: safe.safeAreaInsets.top + 16)
                }
            }
            .ignoresSafeArea()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Drawn at least 1240 points wide, so that a narrower window does not rescale it as it changes
    /// shape. The picture is 2383 x 1728, so at that width it is 899 points tall, and a taller or
    /// wider window does scale it up.
    private func cloth(_ size: CGSize) -> some View {
        Image(decorative: "Cloth")
            .resizable()
            .scaledToFill()
            .frame(width: max(size.width, 1240), height: size.height, alignment: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
    }

    /// Animated whenever the screen or its set of dishes changes. A new size changes the set by
    /// crossing 600 wide, or because the words now cover or clear a plate. One that leaves the set
    /// as it was moves the plates straight there.
    private func dishes(_ plates: [Plate], in size: CGSize) -> some View {
        // With Reduce Motion a plate laid for another screen is another view, so it fades in where
        // it lies instead of travelling. Behind a card it is the same for every screen.
        let laidFor = TableLayout.isCard(width: size.width) ? "card" : "\(table.scene)"
        return ZStack(alignment: .topLeading) {
            ForEach(plates.map { Placed(plate: $0, laidFor: reduceMotion ? laidFor : nil) }) { placed in
                dish(placed.plate)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(Motion.spring(reduceMotion), value: Arrangement(scene: table.scene, dishes: Set(plates.map(\.dish))))
    }

    private func dish(_ plate: Plate) -> some View {
        DishPicture(dish: plate.dish, diameter: plate.diameter)
            .position(plate.centre)
            // With Reduce Motion a plate that stays is moved straight there, even by a change that
            // fades another one in or out. Inside the transition, so that the fade is left alone.
            .transaction { if reduceMotion { $0.animation = nil } }
            .transition(.opacity)
    }

    /// Keeps the time and battery readable over a dark plate.
    private func clockFade(height: CGFloat) -> some View {
        LinearGradient(
            colors: [Palette.background.opacity(0.85), Palette.background.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: height)
    }
}

/// A dish, seen from above. VoiceOver passes over it.
struct DishPicture: View {
    let dish: Dish
    let diameter: CGFloat

    var body: some View {
        Image(decorative: dish.rawValue)
            .resizable()
            .frame(width: diameter, height: diameter)
            .clipShape(.circle)
            .tableShadow()
    }
}

extension View {
    /// The shadow of a dish, or of anything else set on the table.
    func tableShadow() -> some View {
        modifier(TableShadow())
    }
}

private struct TableShadow: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        content.shadow(color: Palette.shadow.opacity(isDark ? 0.62 : 0.34), radius: isDark ? 17 : 15, y: isDark ? 18 : 16)
    }
}

/// What is on the table, whatever size it is. A set: a sheet and a card draw the same dishes in a
/// different order.
private struct Arrangement: Equatable {
    let scene: TableScene
    let dishes: Set<Dish>
}

/// A plate as the screen sees it: the same one moved, or a different one when `laidFor` differs.
private struct Placed: Identifiable {
    let id: String
    let plate: Plate

    init(plate: Plate, laidFor: String?) {
        self.plate = plate
        id = "\(plate.dish) \(laidFor ?? "")"
    }
}
