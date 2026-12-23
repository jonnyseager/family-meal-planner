import SwiftUI
import Testing
@testable import MealPlanner

struct SeatingTests {
    @Test func fourSitRoundTheDish() {
        #expect(Seating.seats(for: 4) == [
            Seat(row: 0, column: 0), Seat(row: 0, column: 2),
            Seat(row: 1, column: 0), Seat(row: 1, column: 2),
        ])
        #expect(Seating.addSeat(for: 4) == nil)
    }

    @Test func sevenLeaveTheMiddleForTheDish() {
        #expect(Seating.seats(for: 7) == [
            Seat(row: 0, column: 0), Seat(row: 0, column: 1), Seat(row: 0, column: 2),
            Seat(row: 1, column: 0), Seat(row: 1, column: 2),
            Seat(row: 2, column: 0), Seat(row: 2, column: 1),
        ])
        #expect(Seating.addSeat(for: 7) == Seat(row: 2, column: 2))
    }

    @Test(arguments: [5, 8]) func aloneInItsRowAddIsInTheMiddle(count: Int) {
        #expect(Seating.addSeat(for: count)?.column == 1)
    }

    @Test(arguments: 1...20) func nobodySharesASeatOrTakesTheDishs(count: Int) {
        let seats = Seating.seats(for: count)
        let taken = (seats + [Seating.addSeat(for: count)].compactMap { $0 }).map { "\($0)" }
        #expect(seats.count == count)
        #expect(Set(taken).count == taken.count)
        #expect(count < 5 || !taken.contains("\(Seat(row: 1, column: 1))"))
    }

    /// Adding someone never moves anyone but the fifth's family.
    @Test(arguments: [1...4, 5...20]) func theRestStayInTheirSeats(counts: ClosedRange<Int>) {
        for count in counts.dropLast() {
            #expect(Array(Seating.seats(for: count + 1).prefix(count)) == Seating.seats(for: count))
        }
    }
}

/// The table as it is laid out, with real places on it.
@MainActor
struct FamilyTableTests {
    /// The widths of the smallest iPhone with Display Zoom, the smallest without, a usual one, and
    /// an iPad's table beside its card.
    nonisolated private static let widths: [CGFloat] = [320, 375, 402, 647]

    /// Nor does a label come near the plate under it, which would look like that plate's.
    @Test(arguments: widths, [DynamicTypeSize.large, .xxxLarge])
    func noTwoPlacesMeet(width: CGFloat, typeSize: DynamicTypeSize) throws {
        for count in 1...12 {
            // Every place as tall as it gets, or with nothing under the name.
            for person in [DraftPerson(name: "Mum and Dad", allergies: [.nuts]), DraftPerson(name: "Jo")] {
                let laid = try lay(Array(repeating: person, count: count), width: width, typeSize: typeSize)
                let frames = laid.frames
                try #require(frames.count == count + 2)
                for (index, frame) in frames.enumerated() {
                    #expect(frame.minX >= 0 && frame.maxX <= width, "Number \(index) of \(count) is off the side")
                    #expect(frame.minY >= 38 && frame.maxY <= laid.height, "Number \(index) of \(count) is off the table")
                    for other in frames.indices.dropFirst(index + 1) {
                        // 12 apart, less any rounding.
                        #expect(
                            !frame.insetBy(dx: 0, dy: -11.5).intersects(frames[other]),
                            "Numbers \(index) and \(other) of \(count) are too close"
                        )
                    }
                }
            }
        }
    }

    @Test func addingUpToFourMovesNobody() throws {
        let people = ["Sam", "Alex", "Leo", "Mia"].map { DraftPerson(name: $0, allergies: [.nuts]) }
        let four = try lay(people, width: 402, typeSize: .large).frames
        for count in 1...3 {
            let fewer = try lay(Array(people.prefix(count)), width: 402, typeSize: .large).frames
            #expect(Array(fewer.prefix(count)) == Array(four.prefix(count)))
            #expect(fewer.suffix(2) == four.suffix(2), "\"Add a person\" or the dish moved")
        }
    }

    /// A name that is one word is on one line, or everyone is in the list instead.
    @Test(arguments: ["Christopher", "Muhammad", "Alexander", "Bartholomew", "Maximilian", "Charlotte"])
    func noNameIsBrokenBetweenLetters(name: String) throws {
        for (width, count) in [(375, 4), (402, 4), (402, 7), (430, 4), (647, 4)] as [(CGFloat, Int)] {
            for typeSize in [DynamicTypeSize.small, .large, .xLarge, .xxxLarge] {
                let people = [DraftPerson(name: name)] + Array(repeating: DraftPerson(name: "Jo"), count: count - 1)
                let laid = try lay(people, width: width, typeSize: typeSize)
                guard laid.hasRoom else { continue }
                #expect(
                    laid.frames[0].height == laid.frames[1].height,
                    "\(laid.frames[0]) with \(count) on \(width) at \(typeSize)"
                )
            }
        }
    }

    private final class Frames { var all: [Int: CGRect] = [:] }

    /// Where everyone is, then "Add a person" and then the dish, on a table with the least height it can have, or
    /// that of the picture.
    private func lay(
        _ people: [DraftPerson], width: CGFloat, typeSize: DynamicTypeSize
    ) throws -> (frames: [CGRect], height: CGFloat, hasRoom: Bool) {
        let count = people.count
        let isCard = width >= 500
        let isCrowd = Seating.isCrowd(count)
        let size: SetupPlace.Size = isCard ? .card : isCrowd || width < 402 ? .small : .phone
        let found = Frames()
        let words = SetupPlace.WidestWord(people: people, size: size)
            .background { report(0, to: found) }
            .coordinateSpace(.named("table"))
            .environment(\.dynamicTypeSize, typeSize)
        _ = try #require(ImageRenderer(content: words).uiImage)
        let widestWord = try #require(found.all[0]).width
        found.all = [:]

        let table = FamilyTable(count: count, size: size, widestWord: widestWord, isCard: isCard, top: 38) {
            Color.clear
                .frame(width: size.dish, height: size.dish)
                .background { report(count + 1, to: found) }
                .onTable(.middle, circle: size.dish)
            ForEach(Array(zip(people, Seating.seats(for: count)).enumerated()), id: \.offset) { index, place in
                SetupPlace(person: place.0, index: index, tag: .family(place.0), size: size)
                    .background { report(index, to: found) }
                    .onTable(.seat(place.1), circle: size.rim)
            }
            AddPlace(size: size, isCrowd: isCrowd)
                .background { report(count, to: found) }
                .onTable(
                    Seating.addSeat(for: count).map(TableSpot.seat) ?? .underMiddle,
                    circle: AddPlace.diameter(size: size, isCrowd: isCrowd)
                )
        }
        .frame(width: width)
        // The picture's table has room to spare for four.
        .frame(minHeight: isCrowd ? 0 : 531)
        .coordinateSpace(.named("table"))
        .environment(\.dynamicTypeSize, typeSize)

        // Lays it out there and then, with no window.
        let height = try #require(ImageRenderer(content: table).uiImage).size.height
        return (
            found.all.sorted { $0.key < $1.key }.map(\.value), height,
            FamilyTable.hasRoom(for: widestWord, size: size, across: width)
        )
    }

    private func report(_ index: Int, to found: Frames) -> some View {
        GeometryReader { space in
            let _ = found.all[index] = space.frame(in: .named("table"))
            Color.clear
        }
    }
}
