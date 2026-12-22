import SwiftUI

/// The linen cloth and the dishes on it, behind the welcome screens. Decoration only.
struct TableBackdrop: View {
    let table: Table
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // Read outside what ignores the safe area: inside, there is none to read.
        GeometryReader { safe in
            GeometryReader { screen in
                let plates = TableLayout.plates(for: table.scene, in: screen.size, clearOf: table.words)
                ZStack(alignment: .topLeading) {
                    cloth(screen.size)
                    ForEach(plates.map { Placed(plate: $0, staysPut: reduceMotion) }) { placed in
                        dish(placed.plate)
                    }
                    clockFade(height: safe.safeAreaInsets.top + 16)
                }
                .animation(Motion.spring(reduceMotion), value: plates)
            }
            .ignoresSafeArea()
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Never narrower than the widest window, so that it does not rescale as one changes shape.
    private func cloth(_ size: CGSize) -> some View {
        Image(decorative: "Cloth")
            .resizable()
            .scaledToFill()
            .frame(width: max(size.width, 1240), height: size.height, alignment: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
    }

    private func dish(_ plate: Plate) -> some View {
        let isDark = colorScheme == .dark
        return Image(decorative: plate.dish.rawValue)
            .resizable()
            .frame(width: plate.diameter, height: plate.diameter)
            .clipShape(.circle)
            .shadow(color: Palette.shadow.opacity(isDark ? 0.62 : 0.34), radius: isDark ? 17 : 15, y: isDark ? 18 : 16)
            .position(plate.centre)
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

/// A plate as the screen sees it: the same one moved, or with Reduce Motion a different one.
private struct Placed: Identifiable {
    let id: String
    let plate: Plate

    init(plate: Plate, staysPut: Bool) {
        self.plate = plate
        id = staysPut ? "\(plate.dish) \(plate.centre) \(plate.diameter)" : plate.dish.rawValue
    }
}
