import SwiftUI

/// Places two things: the table, then the sheet. One layout for every window, so that a window
/// changing shape moves them and rebuilds neither.
struct SetupLayout: Layout {
    /// The sheet at the bottom of a narrow window, or a card beside or under the table in a wide one.
    enum Shape { case sheet, cardBeside, cardUnder }

    static func shape(for size: CGSize) -> Shape {
        guard TableLayout.isCard(width: size.width) else { return .sheet }
        return size.width > size.height ? .cardBeside : .cardUnder
    }

    /// What the sheet leaves, never less than `minimum` or more than `drawn`.
    static func tableHeight(available: CGFloat, drawn: CGFloat, minimum: CGFloat, sheet: CGFloat) -> CGFloat {
        max(minimum, min(drawn, available - sheet))
    }

    /// What a card beside the table takes of the window's width.
    static let besideWidth: CGFloat = 446 + 40

    let room: SetupRoom
    /// Where the sheet's top is drawn, inside the safe area.
    let drawn: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: room.inside.width, height: frames(subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = frames(subviews)
        for (subview, frame) in zip(subviews, [frames.table, frames.sheet]) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func frames(_ subviews: Subviews) -> (table: CGRect, sheet: CGRect, height: CGFloat) {
        let (table, sheet) = (subviews[0], subviews[1])
        let window = room.inside
        func least(width: CGFloat) -> CGFloat {
            table.sizeThatFits(ProposedViewSize(width: width, height: 0)).height
        }
        func words(width: CGFloat) -> CGFloat {
            sheet.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }

        switch room.shape {
        case .sheet:
            let words = words(width: window.width)
            let top = Self.tableHeight(
                available: window.height, drawn: drawn, minimum: least(width: window.width), sheet: words
            )
            // To the bottom, so that its button is at the foot.
            let height = max(words, window.height - top)
            return (
                CGRect(x: 0, y: 0, width: window.width, height: top),
                CGRect(x: 0, y: top, width: window.width, height: height),
                top + height
            )
        case .cardBeside:
            let width = room.tableWidth
            let card = Self.besideWidth - 40
            let words = words(width: card)
            // In the middle of the window, however far a big family goes on below it.
            let top = max((window.height - words) / 2, Space.xl)
            let height = max(least(width: width), window.height)
            return (
                CGRect(x: 0, y: 0, width: width, height: height),
                CGRect(x: width, y: top, width: card, height: words),
                max(height, top + words + Space.xl)
            )
        case .cardUnder:
            let card = min(560, window.width - 2 * Space.xl)
            let words = words(width: card)
            // From the bottom of the window, part of which is the home indicator's.
            let under = max(60 - room.safeArea.bottom, 0)
            let top = Self.tableHeight(
                available: window.height - under, drawn: .infinity, minimum: least(width: window.width), sheet: words
            )
            return (
                CGRect(x: 0, y: 0, width: window.width, height: top),
                CGRect(x: (window.width - card) / 2, y: top, width: card, height: words),
                top + words + under
            )
        }
    }
}

/// The window setup is in, as it is with no keyboard up, and what fits there.
struct SetupRoom: Equatable {
    /// Inside the safe area.
    var inside: CGSize
    var safeArea: EdgeInsets
    /// How far in the buttons of the window itself come at its top left. Only an iPad's can have them.
    var windowButtons: CGFloat = 0
    /// The Family tab, which shows the same table. Its card is always under the table, and there is no
    /// "Add a person" under the dish.
    var isFamilyTab = false

    /// The whole window.
    var screen: CGSize {
        CGSize(
            width: inside.width + safeArea.leading + safeArea.trailing,
            height: inside.height + safeArea.top + safeArea.bottom
        )
    }

    var shape: SetupLayout.Shape {
        let shape = SetupLayout.shape(for: screen)
        return isFamilyTab && shape == .cardBeside ? .cardUnder : shape
    }
    var isCard: Bool { shape != .sheet }

    var tableWidth: CGFloat {
        shape == .cardBeside ? max(inside.width - SetupLayout.besideWidth, 0) : inside.width
    }

    /// What the bar takes at the top of the table. On a card it is with the words.
    var barHeight: CGFloat { isCard ? Space.xl : SetupBar.top + SetupBar.height + Space.s }

    /// A height on the picture of an iPhone, 852 tall, measured on this one from its safe area.
    func height(drawnAt y: CGFloat) -> CGFloat {
        y * screen.height / 852 - safeArea.top
    }

    /// How much larger or smaller than the picture's dishes are drawn on an iPhone.
    var scale: CGFloat { min(screen.width / 393, screen.height / 852) }

    /// A point on the picture of an iPhone, for `TableSpot.at`.
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: (x / 393 - 0.5) * screen.width, y: height(drawnAt: y))
    }

    /// The sizes a family's places can be on a step, the largest first.
    func placeSizes(for count: Int, on step: SetupStep) -> [SetupPlace.Size] {
        // More than four need three rows, and a short screen has no height to spare.
        let hasSmallOnly = Seating.isCrowd(count) || screen.height < 700
        // Beside a card everyone stays as they are, whatever the step.
        let sizes: [SetupPlace.Size] = switch isCard ? .family : step {
        case .lunch:
            (hasSmallOnly ? [] : [.init(plate: 92, dish: 132)]) + [.init(plate: 68, dish: 132)]
        case .budget:
            [.init(plate: 66, dish: 168), .init(plate: 66, dish: 128)]
        case .family, .together, .snacks, .shop, .confirm:
            (hasSmallOnly ? [] : [.init(plate: 84, dish: 150)]) + [.init(plate: 68, dish: 128)]
        }
        // A card can leave a table as narrow as a phone's.
        guard isCard, tableWidth >= 500 else { return sizes }
        return [.init(plate: 128, dish: 250, lettering: .large)] + sizes
    }

    /// How the pictures spread everyone out on a step.
    func spread(for count: Int, on step: SetupStep) -> Spread {
        // Only the family step has "Add a person" under the dish.
        let canAdd = step == .family && !isFamilyTab
        if isCard { return Spread(reach: 0.28, rows: [0.3, 0.62], middle: canAdd ? [0.52, 0.84] : [0.44]) }
        if Seating.isCrowd(count) { return Spread(reach: 0.332, rows: [], middle: []) }
        // With nothing under it the dish is between the two rows, and they have the height to themselves.
        if isFamilyTab { return Spread(reach: 0.317, rows: [0.28, 0.48], middle: [0.345]) }
        return switch step {
        case .lunch: Spread(reach: 0.297, rows: [0.27, 0.63], middle: [0.44])
        case .budget: Spread(reach: 0.341, rows: [0.41, 0.59], middle: [0.53])
        case .family, .together, .snacks, .shop, .confirm:
            Spread(reach: 0.317, rows: [0.13, 0.3], middle: [0.41, 0.7])
        }
    }

    /// The largest places with room for the widest word anyone has, which is a different width in
    /// each lettering. Nil when it fits in none.
    func placeSize(
        for count: Int, on step: SetupStep, widestWords: [SetupPlace.Lettering: CGFloat]
    ) -> SetupPlace.Size? {
        placeSizes(for: count, on: step).first {
            FamilyTable.hasRoom(for: widestWords[$0.lettering] ?? 0, size: $0, across: tableWidth)
        }
    }
}

extension SetupRoom {
    init(_ space: GeometryProxy, isFamilyTab: Bool = false) {
        self.init(
            inside: space.size, safeArea: space.safeAreaInsets,
            windowButtons: space.containerCornerInsets.topLeading.width, isFamilyTab: isFamilyTab
        )
    }
}
