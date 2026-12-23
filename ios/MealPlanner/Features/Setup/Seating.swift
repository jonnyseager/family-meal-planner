import SwiftUI

/// A place at the family table. Columns are 0, 1 and 2.
struct Seat: Equatable {
    let row: Int
    let column: Int
}

/// Who sits where. People keep the same place on every step that shows them.
enum Seating {
    /// Up to four sit in the outer columns, two to a row, with the dish and then "Add" in the middle one.
    /// From five they fill the rows in reading order round the dish, which has the middle of the second row.
    static func seats(for count: Int) -> [Seat] {
        guard isCrowd(count) else {
            return (0..<count).map { Seat(row: $0 / 2, column: $0 % 2 * 2) }
        }
        return (0..<count).map(crowdSeat)
    }

    /// The next seat after the last person. In the middle column when it would be alone in its row. Nil up to four.
    static func addSeat(for count: Int) -> Seat? {
        guard isCrowd(count) else { return nil }
        let next = crowdSeat(count)
        return next.column == 0 ? Seat(row: next.row, column: 1) : next
    }

    static func isCrowd(_ count: Int) -> Bool { count > 4 }

    /// In reading order, passing over the dish.
    private static func crowdSeat(_ index: Int) -> Seat {
        let space = index < 4 ? index : index + 1
        return Seat(row: space / 3, column: space % 3)
    }
}

/// How a step's picture spreads up to four people over its table.
struct Spread: Equatable {
    /// From the middle of the table to the outer columns, as a share of its width.
    let reach: CGFloat
    /// How much of the height to spare is above each row of people, and above each thing in the
    /// middle. With another number of rows, as from five people, they share it evenly.
    let rows: [CGFloat]
    let middle: [CGFloat]
}

/// Where something goes on the table.
enum TableSpot: Equatable {
    case seat(Seat)
    /// What everyone sits round.
    case middle
    /// "Add a person" for up to four: under the dish.
    case underMiddle
    /// Its circle's centre, measured from the middle of the table's top edge. The sheet can cover
    /// it, unless it `staysClear`: then the table is never too short for all of it, words included.
    case at(CGPoint, staysClear: Bool = false)
}

extension View {
    /// Lays this on a `FamilyTable`. `circle` is the diameter of the round part at its top, which
    /// is what lines up with the others in its row.
    func onTable(_ spot: TableSpot, circle: CGFloat) -> some View {
        layoutValue(key: OnTable.self, value: OnTable(spot: spot, circle: circle))
    }
}

private struct OnTable: LayoutValueKey {
    static let defaultValue: OnTable? = nil

    let spot: TableSpot
    let circle: CGFloat
}

/// Lays people, dishes and "Add a person" out by their `TableSpot`. No two seats overlap, whatever
/// their names and labels need: the table gets taller instead. What is `at` a point goes there, over
/// or under anything else. Proposed no height, it says how short it can be.
struct FamilyTable: Layout {
    /// At the table, not on this step: the seats are the same whether or not everyone is shown.
    let count: Int
    let size: SetupPlace.Size
    /// The widest word anyone has, which has to fit in their place.
    let widestWord: CGFloat
    let spread: Spread
    /// The room the bar above takes.
    let top: CGFloat

    /// Between two places, one above the other. More than there is between a name and its own label,
    /// so that nobody's allergies look like those of the person below.
    private static let gap = Space.m
    private static let sideGap: CGFloat = 4
    private static let edge: CGFloat = 8

    /// Whether a word so wide, and a plate, fit in one place. If not, everyone goes in a list.
    static func hasRoom(for word: CGFloat, size: SetupPlace.Size, across width: CGFloat) -> Bool {
        max(word, size.rim) <= widestPlace(across: width, size: size)
    }

    private static func widestPlace(across width: CGFloat, size: SetupPlace.Size) -> CGFloat {
        min(width / 2 - size.dish / 2 - sideGap - edge, size.dish)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let least = arrange(subviews, width: width, height: 0).height
        return CGSize(width: width, height: max(least, proposal.height ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(subviews, width: bounds.width, height: bounds.height)
        for (subview, place) in zip(subviews, arrangement.places) {
            subview.place(
                at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.top),
                anchor: .top,
                proposal: ProposedViewSize(width: place.width, height: nil)
            )
        }
    }

    private struct Place {
        /// Of its middle.
        var x: CGFloat
        var top: CGFloat
        var width: CGFloat?
    }

    /// Something in a stack: how far it goes above and below the line through its circle's centre.
    private struct Item {
        /// Nil for an empty seat, which only keeps its room.
        let subview: Int?
        let column: Int
        let above: CGFloat
        let below: CGFloat
    }

    private func arrange(_ subviews: Subviews, width: CGFloat, height: CGFloat) -> (places: [Place], height: CGFloat) {
        let columns = columns(across: width)
        var places = [Place](repeating: Place(x: 0, top: 0), count: subviews.count)
        /// People and what is in their rows, by row. Up to four, the middle column goes its own way.
        var rows: [Int: [Item]] = [:]
        var middle: [Int: [Item]] = [:]
        /// Where the lowest thing that stays clear of the sheet ends.
        var clear: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            guard let laid = subview[OnTable.self] else { continue }
            let radius = laid.circle / 2
            func item(column: Int) -> Item {
                let offered = column == 1 && !Seating.isCrowd(count) ? size.dish : columns.place
                places[index].width = offered
                let below = subview.sizeThatFits(ProposedViewSize(width: offered, height: nil)).height - radius
                return Item(subview: index, column: column, above: radius, below: below)
            }
            switch laid.spot {
            case .at(let centre, let staysClear):
                places[index] = Place(x: width / 2 + centre.x, top: centre.y - radius)
                if staysClear {
                    clear = max(clear, centre.y - radius + subview.sizeThatFits(.unspecified).height)
                }
            case .seat(let seat):
                rows[seat.row, default: []].append(item(column: seat.column))
            case .middle where Seating.isCrowd(count):
                // A little lower than the plates beside it, as they have names under them.
                rows[1, default: []].append(
                    Item(subview: index, column: 1, above: radius - Space.m, below: radius + Space.m)
                )
            case .middle:
                middle[0, default: []].append(Item(subview: index, column: 1, above: radius, below: radius))
            case .underMiddle:
                middle[1, default: []].append(item(column: 1))
            }
        }

        // Up to four there are always two rows, so that adding someone moves nobody.
        if !Seating.isCrowd(count), rows[1] == nil {
            rows[1] = rows[0]?.map { Item(subview: nil, column: $0.column, above: $0.above, below: $0.below) }
        }
        let stacks = [rows, middle].map { stack in stack.keys.sorted().compactMap { stack[$0] } }
        let least = stacks.map { Self.stack($0, from: top) }
        let leastHeight = max(max(least.map(\.bottom).max() ?? 0, top) + Space.l, clear + Space.s)

        for (index, stack) in stacks.enumerated() {
            // Room to spare goes between the rows. Everything moves down by more than the row above
            // it, so nothing that was apart can meet.
            let spare = max(height - least[index].bottom - Space.l, 0)
            let drawn = index == 0 ? spread.rows : spread.middle
            let shares = Seating.isCrowd(count) || drawn.count != stack.count
                ? stack.indices.map { CGFloat($0 + 1) / CGFloat(stack.count + 1) } : drawn
            for (row, items) in stack.enumerated() {
                let centre = least[index].centres[row] + spare * shares[row]
                for item in items {
                    guard let subview = item.subview else { continue }
                    places[subview].x = width / 2 + CGFloat(item.column - 1) * columns.reach
                    places[subview].top = centre - item.above
                }
            }
        }
        return (places, leastHeight)
    }

    /// The width of a place, and how far the outer columns are from the middle one.
    private func columns(across width: CGFloat) -> (place: CGFloat, reach: CGFloat) {
        let widest = max(Self.widestPlace(across: width, size: size), 0)
        let drawn = width * spread.reach
        let toDish = size.dish / 2 + Self.sideGap
        let place = min(max(widestWord, size.rim, 2 * (drawn - toDish)), widest)
        // As drawn, unless a long word needs the plates nearer the edge.
        return (place, min(max(drawn, toDish + place / 2), width / 2 - Self.edge - place / 2))
    }

    /// The centre line of each row, all as high as they go without anything meeting what is above
    /// it in its own column, and where the lowest ends.
    private static func stack(_ rows: [[Item]], from top: CGFloat) -> (centres: [CGFloat], bottom: CGFloat) {
        var bottoms: [Int: CGFloat] = [:]
        var centres: [CGFloat] = []
        for row in rows {
            let centre = row.map { (bottoms[$0.column].map { $0 + gap } ?? top) + $0.above }.max() ?? top
            for item in row {
                bottoms[item.column] = max(bottoms[item.column] ?? 0, centre + item.below)
            }
            centres.append(centre)
        }
        return (centres, bottoms.values.max() ?? top)
    }
}
