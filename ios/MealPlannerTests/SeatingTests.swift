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
    /// one, a large one, the smallest window an 11-inch iPad allows, and an iPad mini on its side.
    nonisolated private static let windows = [
        CGSize(width: 320, height: 568), CGSize(width: 375, height: 667), CGSize(width: 375, height: 812),
        CGSize(width: 402, height: 874), CGSize(width: 430, height: 932), smallestOnIPad,
        CGSize(width: 1133, height: 744),
    ]
    nonisolated private static let smallestOnIPad = CGSize(width: 375, height: 486)

    /// Those, and more with a card. Beside a card in the narrowest window with room for the meals, and in
    /// the shortest. Above a card on an iPad, and in the narrowest and the shortest windows that have one
    /// there.
    nonisolated private static let mealWindows = windows + [
        CGSize(width: 819, height: 650), CGSize(width: 1000, height: 486), CGSize(width: 834, height: 1210),
        CGSize(width: 600, height: 1000), CGSize(width: 600, height: 600),
    ]

    /// Each in the usual text size and a large one. The smallest is here because it is the closest of all:
    /// its names clear the plate below by the least that is allowed, with almost nothing to spare, so a
    /// small change to a dish or the bar shows here first. In the large size its meals are chips.
    nonisolated private static let mealTables = mealWindows.flatMap { window in
        [DynamicTypeSize.large, .xxxLarge].map { (window, $0) }
    }.filter { $0 != (smallestOnIPad, .xxxLarge) }

    /// The two dishes on the table when everyone is in a list, down to the narrowest window with a card
    /// beside it.
    @Test(arguments: [
        CGSize(width: 1194, height: 834), CGSize(width: 1024, height: 768), CGSize(width: 819, height: 650),
        CGSize(width: 700, height: 486), CGSize(width: 600, height: 486),
    ])
    func dishesBesideACardAreWholeAndApart(window: CGSize) throws {
        let room = room(window)
        try #require(room.shape == .cardBeside)
        let dishes = room.dishesBesideCard
        for (dish, diameter, centre) in dishes {
            #expect(abs(centre.x) + diameter / 2 <= room.tableWidth / 2, "The \(dish) is off the side")
            #expect(centre.y - diameter / 2 >= 0, "The \(dish) is off the top")
            #expect(centre.y + diameter / 2 <= window.height, "The \(dish) is off the bottom")
        }
        let (one, other) = (dishes[0], dishes[1])
        #expect(
            hypot(one.centre.x - other.centre.x, one.centre.y - other.centre.y) >= (one.diameter + other.diameter) / 2,
            "They are on each other"
        )
    }

    /// How much of a window the clock takes, for want of the device. The app is told by the system.
    private static func clock(in window: CGSize) -> CGFloat {
        window.width >= 600 ? 24 : window.height < 700 ? 20 : 62
    }

    private func room(_ window: CGSize) -> SetupRoom {
        SetupRoom(inside: window, safeArea: EdgeInsets())
    }

    /// Nor does a label come near the plate under it, which would look like that plate's.
    @Test(arguments: windows, [DynamicTypeSize.large, .xxxLarge])
    func noTwoPlacesMeet(window: CGSize, typeSize: DynamicTypeSize) throws {
        let width = room(window).tableWidth
        for (step, counts) in [(SetupStep.family, 1...12), (.lunch, 1...12), (.budget, 1...4)] {
            for count in counts {
                // Every place as tall as it gets, or with nothing under the name.
                for person in [DraftPerson(name: "Mum and Dad", allergies: [.nuts]), DraftPerson(name: "Jo")] {
                    let laid = try lay(copies(of: person, count), in: window, typeSize: typeSize, on: step)
                    let frames = laid.frames
                    let which = "of \(count) on \(step)"
                    try #require(frames.count == count + (step == .family ? 2 : 1))
                    for (index, frame) in frames.enumerated() {
                        #expect(frame.minX >= 0 && frame.maxX <= width, "Number \(index) \(which) is off the side")
                        #expect(
                            frame.minY >= room(window).barHeight && frame.maxY <= laid.height,
                            "Number \(index) \(which) is off the table"
                        )
                        for other in frames.indices.dropFirst(index + 1) {
                            // 12 apart, less any rounding.
                            #expect(
                                !frame.insetBy(dx: 0, dy: -11.5).intersects(frames[other]),
                                "Numbers \(index) and \(other) \(which) are too close"
                            )
                        }
                    }
                }
            }
        }
    }

    /// The meals to choose are at drawn points, so nothing in the layout keeps them apart. A chosen
    /// one has a ring and a tick as well.
    @Test(arguments: mealTables)
    func noMealMeetsAnother(window: CGSize, typeSize: DynamicTypeSize) throws {
        let room = roomUnderTheClock(window)
        let (plates, height) = try layMeals(in: room, typeSize: typeSize)
        let ring = MealPlate.ring
        let (breakfast, lunch, dinner) = (plates[0], plates[1], plates[2])
        #expect(max(breakfast.maxY, lunch.maxY) + 2 <= dinner.minY - ring, "A name meets the plate below it")
        #expect(breakfast.maxX <= lunch.minX)
        // A ring is as thick round a small dish, and takes up to a point of the space above it.
        #expect(breakfast.minY - ring >= room.barHeight - (room.isCard ? 1 : 0), "It is under the bar")
        #expect(dinner.maxY + 7.5 <= height, "The sheet covers Dinner's name")
        var nameHeight: CGFloat = 0
        for meal in Meal.allCases {
            let name = try nameSize(of: meal, in: room, typeSize: typeSize)
            nameHeight = name.height
            let place = room.place(of: meal)
            #expect(name.width <= place.width, "\(meal.name) has no room for its name")
            #expect(place.diameter <= place.width, "\(meal.name) is wider than its button")
        }
        #expect(room.hasRoomForMeals(nameHeight: nameHeight))
        for (index, frame) in plates.enumerated() {
            // The tick is 36 across, and its middle is nearly on the ring.
            let radius = room.place(of: Meal.allCases[index]).diameter / 2
            let half = max(frame.width / 2, radius + ring, radius * 0.73 + 18)
            #expect(
                frame.midX - half >= 0 && frame.midX + half <= room.tableWidth,
                "\(Meal.allCases[index].name) is \(frame.midX - half) to \(frame.midX + half) of \(room.tableWidth)"
            )
        }
    }

    /// An iPad window can be narrow and short. Where a name would meet the plate below it, the meals
    /// are not on the table.
    @Test(arguments: [
        (CGSize(width: 500, height: 450), DynamicTypeSize.large, false),
        (CGSize(width: 500, height: 550), .large, true),
        (CGSize(width: 500, height: 550), .xxxLarge, false),
        (CGSize(width: 500, height: 650), .xxxLarge, true),
        (smallestOnIPad, .xxxLarge, false),
    ])
    func mealsThatWouldMeetAreNotOnTheTable(window: CGSize, typeSize: DynamicTypeSize, hasRoom: Bool) throws {
        let room = roomUnderTheClock(window)
        let plates = try layMeals(in: room, typeSize: typeSize).plates
        #expect((plates[0].maxY + 2 <= plates[2].minY - MealPlate.ring) == hasRoom)
        let name = try nameSize(of: .breakfast, in: room, typeSize: typeSize)
        #expect(room.hasRoomForMeals(nameHeight: name.height) == hasRoom)
    }

    /// The clock takes most of what a tall iPhone has above the table.
    private func roomUnderTheClock(_ window: CGSize) -> SetupRoom {
        let clock = Self.clock(in: window)
        return SetupRoom(
            inside: CGSize(width: window.width, height: window.height - clock),
            safeArea: EdgeInsets(top: clock, leading: 0, bottom: 0, trailing: 0)
        )
    }

    private func nameSize(of meal: Meal, in room: SetupRoom, typeSize: DynamicTypeSize) throws -> CGSize {
        let name = Text(meal.name).font(MealPlate.nameFont(room.lettering)).environment(\.dynamicTypeSize, typeSize)
        return try #require(ImageRenderer(content: name).uiImage).size
    }

    /// Where Breakfast, Lunch and Dinner are, all chosen, and how tall the table is.
    private func layMeals(
        in room: SetupRoom, typeSize: DynamicTypeSize
    ) throws -> (plates: [CGRect], height: CGFloat) {
        let plates = Frames()
        let table = FamilyTable(
            count: 4, size: room.placeSizes(for: 4, on: .together)[0], widestWord: 60,
            spread: room.spread(for: 4, on: .together), top: room.barHeight
        ) {
            ForEach(Array(Meal.allCases.enumerated()), id: \.offset) { index, meal in
                let place = room.place(of: meal)
                MealPlate(
                    dish: meal.dish, diameter: place.diameter, name: meal.name, isChosen: true,
                    lettering: room.lettering, width: place.width
                )
                .background { report(index, to: plates) }
                .onTable(place.spot, circle: place.diameter)
            }
        }
        .frame(width: room.tableWidth)
        .coordinateSpace(.named("table"))
        .environment(\.dynamicTypeSize, typeSize)
        let height = try #require(ImageRenderer(content: table).uiImage).size.height
        return try (Meal.allCases.indices.map { try #require(plates.all[$0]) }, height)
    }

    /// The one it runs on says so itself, if it is one of these windows. Some as large have a clock
    /// that takes less, which leaves the table more.
    @Test func theClockTakesNoMoreOnThisDevice() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = try #require(scene.windows.first)
        guard Self.mealWindows.contains(window.bounds.size) else {
            try Test.cancel("\(window.bounds.size) is not one of the windows laid out here")
        }
        #expect(window.safeAreaInsets.top <= Self.clock(in: window.bounds.size))
    }

    /// "Out" has its room before anyone is.
    @Test func clearingAPlaceMovesNobody() throws {
        let window = CGSize(width: 402, height: 874)
        for count in [4, 7] {
            let names = Array(repeating: "Jo", count: count)
            let nobody = names.map { DraftPerson(name: $0) }
            let everybody = names.map { DraftPerson(name: $0, lunchAway: true) }
            #expect(try lay(nobody, in: window, typeSize: .large, on: .lunch).frames
                == lay(everybody, in: window, typeSize: .large, on: .lunch).frames)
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
        var checked = 0
        for (window, count) in Self.windows.map({ ($0, 4) }) + [(CGSize(width: 402, height: 874), 7)] {
            for typeSize in [DynamicTypeSize.small, .large, .xLarge, .xxxLarge] {
                let people = [DraftPerson(name: name)] + copies(of: DraftPerson(name: "Jo"), count - 1)
                let laid = try lay(people, in: window, typeSize: typeSize)
                guard laid.hasRoom else { continue }
                checked += 1
                #expect(
                    laid.frames[0].height == laid.frames[1].height,
                    "\(laid.frames[0]) with \(count) on \(window) at \(typeSize)"
                )
            }
        }
        #expect(checked > 0, "\(name) had a place nowhere, so nothing was checked")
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
        let family = [DraftPerson(name: name)] + copies(of: DraftPerson(name: "Jo"), 3)
        let room = room(window)
        let words = try widestWords(of: family, typeSize: .large)
        #expect(room.placeSize(for: 4, on: .family, widestWords: words)?.plate == plate)
        #expect(
            room.placeSize(for: 4, on: .family, widestWords: Self.words(60))?.plate == (window.height < 700 ? 68 : 84)
        )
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
                let table = FamilyTable(
                    count: 4, size: open.size, widestWord: 60, spread: room.spread(for: 4, on: .family),
                    top: room.barHeight
                ) {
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

    /// People who are alike but for their ids, which SwiftUI tells them apart by.
    private func copies(of person: DraftPerson, _ count: Int) -> [DraftPerson] {
        (0..<count).map { _ in
            var copy = person
            copy.id = UUID()
            return copy
        }
    }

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

    /// Where everyone is, then "Add a person" on the family step, and then the dish, on a table with
    /// the least height it can have, or that of the picture.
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

        let table = FamilyTable(
            count: count, size: size, widestWord: widestWord, spread: room.spread(for: count, on: step),
            top: room.barHeight
        ) {
            Color.clear
                .frame(width: size.dish, height: size.dish)
                .background { report(count + 1, to: found) }
                .onTable(.middle, circle: size.dish)
            ForEach(Array(zip(people, Seating.seats(for: count)).enumerated()), id: \.offset) { index, place in
                SetupPlace(
                    person: place.0, index: index, tag: step == .family ? .family(place.0) : nil, size: size,
                    isOut: step == .lunch ? place.0.lunchAway : nil
                )
                    .background { report(index, to: found) }
                    .onTable(.seat(place.1), circle: size.rim)
            }
            if step == .family {
                AddPlace(size: size, isCrowd: isCrowd)
                    .background { report(count, to: found) }
                    .onTable(
                        Seating.addSeat(for: count).map(TableSpot.seat) ?? .underMiddle,
                        circle: AddPlace.diameter(size: size, isCrowd: isCrowd)
                    )
            }
        }
        .frame(width: room.tableWidth)
        // The picture's table has room to spare for four.
        .frame(minHeight: isCrowd ? 0 : step == .family ? 531 : step == .lunch ? 497 : 381)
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
