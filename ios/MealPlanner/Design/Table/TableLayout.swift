import CoreGraphics

/// The four plates on the welcome screens' table. Each is the name of its picture.
enum Dish: String, CaseIterable {
    case traybake, bolognese, sandwich, porridge
}

struct Plate: Equatable {
    let dish: Dish
    let centre: CGPoint
    let diameter: CGFloat
}

/// Which arrangement a screen wants. `codeResting` is either code screen with the keyboard away.
/// `setup` has none: family setup's dishes are laid with its people, and scroll with them.
enum TableScene {
    case loading, signIn, emailCode, join, codeResting, start, who, setup
}

/// Where the plates lie, for any screen size.
enum TableLayout {
    /// A wide window has a card in the middle of the table, a narrow one a sheet at the bottom.
    static func isCard(width: CGFloat) -> Bool {
        width >= 600
    }

    /// The room a sheet leaves under its words. The home indicator is enough, when there is one and
    /// no keyboard over it.
    static func sheetBottom(homeIndicator: CGFloat, keyboardIsUp: Bool) -> CGFloat {
        homeIndicator > 0 && !keyboardIsUp ? 0 : 20
    }

    /// The plates in the order they are drawn. One whose circle touches `words` is left out.
    static func plates(for scene: TableScene, in size: CGSize, clearOf words: CGRect?) -> [Plate] {
        guard scene != .loading, scene != .setup else { return [] }
        let (drawn, plates) = arrangement(for: scene, in: size)
        let x = size.width / drawn.width
        let y = size.height / drawn.height
        return plates
            .map { Plate(dish: $0.dish, centre: CGPoint(x: $0.centre.x * x, y: $0.centre.y * y), diameter: $0.diameter * min(x, y)) }
            .filter { plate in words.map { !touches(plate, $0) } ?? true }
    }

    /// A mockup's arrangement, and the window size it was drawn at.
    private static func arrangement(for scene: TableScene, in size: CGSize) -> (CGSize, [Plate]) {
        // Behind a card nothing moves from screen to screen.
        if isCard(width: size.width) {
            return size.width > size.height
                ? (CGSize(width: 1210, height: 834), [
                    plate(.traybake, 110, 140, 430),
                    plate(.bolognese, 1120, 190, 400),
                    plate(.porridge, 1016, 722, 290),
                    plate(.sandwich, 176, 700, 350),
                ])
                : (CGSize(width: 834, height: 1210), [
                    plate(.traybake, 150, 150, 430),
                    plate(.bolognese, 752, 206, 390),
                    plate(.porridge, 716, 1040, 280),
                    plate(.sandwich, 170, 1050, 360),
                ])
        }
        return (CGSize(width: 393, height: 852), phone(scene))
    }

    private static func phone(_ scene: TableScene) -> [Plate] {
        switch scene {
        case .loading, .setup:
            []
        case .signIn:
            [
                plate(.sandwich, 58, 52, 190),
                plate(.traybake, 300, 146, 290),
                plate(.bolognese, 52, 298, 250),
                plate(.porridge, 262, 388, 170),
            ]
        case .emailCode:
            [
                plate(.traybake, 78, 86, 280),
                plate(.porridge, 322, 132, 212),
            ]
        case .join:
            [
                plate(.bolognese, 70, 96, 270),
                plate(.sandwich, 318, 118, 220),
            ]
        case .codeResting:
            [
                plate(.traybake, 92, 150, 290),
                plate(.porridge, 338, 66, 190),
                plate(.bolognese, 332, 322, 250),
                plate(.sandwich, 96, 398, 190),
            ]
        case .start:
            [
                plate(.sandwich, 4, 28, 150),
                plate(.traybake, 252, 190, 400),
                plate(.bolognese, 48, 506, 300),
                plate(.porridge, 322, 506, 190),
            ]
        case .who:
            [
                plate(.traybake, 146, 806, 460),
                plate(.sandwich, 398, 592, 180),
            ]
        }
    }

    private static func plate(_ dish: Dish, _ x: CGFloat, _ y: CGFloat, _ diameter: CGFloat) -> Plate {
        Plate(dish: dish, centre: CGPoint(x: x, y: y), diameter: diameter)
    }

    private static func touches(_ plate: Plate, _ rect: CGRect) -> Bool {
        let x = min(max(plate.centre.x, rect.minX), rect.maxX) - plate.centre.x
        let y = min(max(plate.centre.y, rect.minY), rect.maxY) - plate.centre.y
        return hypot(x, y) <= plate.diameter / 2
    }
}
