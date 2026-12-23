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
    /// The smallest iPhone with Display Zoom, the smallest without, a taller one as narrow, a usual
    /// one, a large one, and an iPad mini on its side.
    nonisolated private static let windows = [
        CGSize(width: 320, height: 568), CGSize(width: 375, height: 667), CGSize(width: 375, height: 812),
        CGSize(width: 402, height: 874), CGSize(width: 430, height: 932), CGSize(width: 1133, height: 744),
    ]

    private func room(_ window: CGSize) -> SetupRoom {
        SetupRoom(inside: window, safeArea: EdgeInsets())
    }

    /// Nor does a label come near the plate under it, which would look like that plate's.
    @Test(arguments: windows, [DynamicTypeSize.large, .xxxLarge])
    func noTwoPlacesMeet(window: CGSize, typeSize: DynamicTypeSize) throws {
        let width = room(window).tableWidth
        for count in 1...12 {
            // Every place as tall as it gets, or with nothing under the name.
            for person in [DraftPerson(name: "Mum and Dad", allergies: [.nuts]), DraftPerson(name: "Jo")] {
                let laid = try lay(Array(repeating: person, count: count), in: window, typeSize: typeSize)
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
        let window = CGSize(width: 402, height: 874)
        let four = try lay(people, in: window, typeSize: .large).frames
        for count in 1...3 {
            let fewer = try lay(Array(people.prefix(count)), in: window, typeSize: .large).frames
            #expect(Array(fewer.prefix(count)) == Array(four.prefix(count)))
            #expect(fewer.suffix(2) == four.suffix(2), "\"Add a person\" or the dish moved")
        }
    }

    /// A name that is one word is on one line, or everyone is in the list instead.
    @Test(arguments: ["Christopher", "Muhammad", "Alexander", "Bartholomew", "Maximilian", "Charlotte"])
    func noNameIsBrokenBetweenLetters(name: String) throws {
        for (window, count) in Self.windows.map({ ($0, 4) }) + [(CGSize(width: 402, height: 874), 7)] {
            for typeSize in [DynamicTypeSize.small, .large, .xLarge, .xxxLarge] {
                let people = [DraftPerson(name: name)] + Array(repeating: DraftPerson(name: "Jo"), count: count - 1)
                let laid = try lay(people, in: window, typeSize: typeSize)
                guard laid.hasRoom else { continue }
                #expect(
                    laid.frames[0].height == laid.frames[1].height,
                    "\(laid.frames[0]) with \(count) on \(window) at \(typeSize)"
                )
            }
        }
    }

    /// A long name has smaller plates before it puts everyone in a list. Smaller plates can have
    /// smaller letters too, and then it is as wide as it is in those.
    @Test(arguments: [
        (CGSize(width: 375, height: 667), "Muhammad", 68),
        (CGSize(width: 375, height: 812), "Muhammad", 68),
        (CGSize(width: 402, height: 874), "Muhammad", 84),
        (CGSize(width: 1024, height: 768), "Christopherson", 84),
    ])
    func aLongNameHasSmallerPlatesBeforeAList(window: CGSize, name: String, plate: CGFloat) throws {
        let family = [DraftPerson(name: name)] + Array(repeating: DraftPerson(name: "Jo"), count: 3)
        let room = room(window)
        let words = try widestWords(of: family, typeSize: .large)
        #expect(room.placeSize(for: 4, on: .family, widestWords: words)?.plate == plate)
        #expect(room.placeSize(for: 4, on: .family, widestWords: Self.words(60))?.plate == (window.height < 700 ? 68 : 84))
        #expect(room.placeSize(for: 4, on: .family, widestWords: Self.words(160)) == nil)
    }

    /// Each step's own plates and dish, and a card's on every one of them.
    @Test(arguments: [
        (SetupStep.family, 4, 84, 150), (.family, 5, 68, 128), (.lunch, 4, 92, 132), (.lunch, 5, 68, 132),
        (.budget, 4, 66, 168),
    ] as [(SetupStep, Int, CGFloat, CGFloat)])
    func placesAreAsLargeAsTheStepDrawsThem(step: SetupStep, count: Int, plate: CGFloat, dish: CGFloat) throws {
        let usual = room(CGSize(width: 393, height: 852))
        #expect(usual.placeSize(for: count, on: step, widestWords: Self.words(60)) == .init(plate: plate, dish: dish))
        let short = room(CGSize(width: 375, height: 667))
        #expect(short.placeSize(for: count, on: step, widestWords: Self.words(60))?.plate == min(plate, 68))
        let card = room(CGSize(width: 1194, height: 834))
        #expect(card.placeSize(for: count, on: step, widestWords: Self.words(60))
            == .init(plate: 128, dish: 250, lettering: .large))
    }

    /// A card can leave a table too narrow for its own large plates, but not for a phone's.
    @Test func aNarrowTableBesideACardHasSmallerPlates() {
        let room = room(CGSize(width: 1000, height: 800))
        #expect(room.shape == .cardBeside)
        #expect(room.placeSize(for: 4, on: .family, widestWords: Self.words(60)) == .init(plate: 84, dish: 150))
    }

    /// The open person at a drawn point: the table is tall enough for all of them, so that the
    /// sheet, which starts where it ends, covers neither their plate nor their name.
    @Test(arguments: windows.dropLast(), [DynamicTypeSize.large, .xxxLarge])
    func whatStaysClearIsAboveTheSheet(window: CGSize, typeSize: DynamicTypeSize) throws {
        let room = room(window)
        let open = room.openPlace
        for name in ["Jo", "Grandma and Grandad", "Christopherson"] {
            for label in [nil, SetupPlace.Tag(text: "3 allergies", isAllergy: true)] {
                let found = Frames()
                let table = FamilyTable(count: 4, size: open.size, widestWord: 60, isCard: false, top: 38) {
                    // Decoration, which the sheet can cover.
                    Color.clear
                        .frame(width: 160, height: 160)
                        .onTable(.at(room.point(352, 600)), circle: 160)
                    SetupPlace(person: DraftPerson(name: name), index: 0, tag: label, size: open.size)
                        .frame(width: open.width)
                        .background { report(0, to: found) }
                        .onTable(open.spot, circle: open.size.rim)
                }
                .frame(width: window.width)
                .coordinateSpace(.named("table"))
                .environment(\.dynamicTypeSize, typeSize)
                let height = try #require(ImageRenderer(content: table).uiImage).size.height
                let frame = try #require(found.all[0])
                #expect(abs(frame.minY + open.size.rim / 2 - room.height(drawnAt: 110)) < 0.5)
                #expect(frame.maxY + 7.5 <= height, "\(name) ends at \(frame.maxY) and the table at \(height)")
                #expect(height < room.height(drawnAt: 600), "The dish made the table taller")
            }
        }
    }

    private final class Frames { var all: [Int: CGRect] = [:] }

    /// As if a word were this wide in any lettering.
    private static func words(_ width: CGFloat) -> [SetupPlace.Lettering: CGFloat] {
        Dictionary(uniqueKeysWithValues: SetupPlace.Lettering.allCases.map { ($0, width) })
    }

    private func widestWords(
        of people: [DraftPerson], typeSize: DynamicTypeSize
    ) throws -> [SetupPlace.Lettering: CGFloat] {
        var widths: [SetupPlace.Lettering: CGFloat] = [:]
        for lettering in SetupPlace.Lettering.allCases {
            let found = Frames()
            let words = SetupPlace.WidestWord(people: people, lettering: lettering)
                .background { report(0, to: found) }
                .coordinateSpace(.named("table"))
                .environment(\.dynamicTypeSize, typeSize)
            _ = try #require(ImageRenderer(content: words).uiImage)
            widths[lettering] = try #require(found.all[0]).width
        }
        return widths
    }

    /// Where everyone is, then "Add a person" and then the dish, on a table with the least height it can have, or
    /// that of the picture.
    private func lay(
        _ people: [DraftPerson], in window: CGSize, typeSize: DynamicTypeSize, on step: SetupStep = .family
    ) throws -> (frames: [CGRect], height: CGFloat, hasRoom: Bool) {
        let count = people.count
        let room = room(window)
        let isCrowd = Seating.isCrowd(count)
        let widestWords = try widestWords(of: people, typeSize: typeSize)
        let fitting = room.placeSize(for: count, on: step, widestWords: widestWords)
        // With no room everyone is in a list, but the smallest places must not meet even so.
        let size = try fitting ?? #require(room.placeSizes(for: count, on: step).last)
        let widestWord = try #require(widestWords[size.lettering])
        let found = Frames()

        let table = FamilyTable(count: count, size: size, widestWord: widestWord, isCard: room.isCard, top: 38) {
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
        .frame(width: room.tableWidth)
        // The picture's table has room to spare for four.
        .frame(minHeight: isCrowd ? 0 : 531)
        .coordinateSpace(.named("table"))
        .environment(\.dynamicTypeSize, typeSize)

        // Lays it out there and then, with no window.
        let height = try #require(ImageRenderer(content: table).uiImage).size.height
        return (
            found.all.sorted { $0.key < $1.key }.map(\.value), height,
            fitting != nil
        )
    }

    private func report(_ index: Int, to found: Frames) -> some View {
        GeometryReader { space in
            let _ = found.all[index] = space.frame(in: .named("table"))
            Color.clear
        }
    }
}
