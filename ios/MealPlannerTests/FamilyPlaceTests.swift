import SwiftUI
import Testing
@testable import MealPlanner

/// Someone in a saved family.
func member(
    _ name: String, age: AgeBand = .a, position: Int = 0, allergies: [Allergen]? = [], isVegetarian: Bool = false
) -> MemberSummary {
    MemberSummary(
        id: UUID(), name: name, age: age, position: position, allergies: allergies, isVegetarian: isVegetarian
    )
}

struct FamilyPlaceTests {
    @Test func theLabelNamesEveryAllergy() {
        #expect(allergyLabel([]) == "No allergies")
        #expect(allergyLabel([.nuts]) == "Nuts")
        #expect(allergyLabel([.gluten, .dairy, .egg]) == "Gluten, dairy, egg")
        #expect(allergyLabel(Allergen.allCases) == "Gluten, dairy, egg, fish, nuts, sesame, soy")
    }

    /// Not known is not the same as none.
    @Test func allergiesThatWereNotReadAreNeverNone() {
        #expect(allergyLabel(nil) == "Allergies not read")
    }

    @Test func theLineUnderANameSaysWhoTheyAre() {
        #expect(aboutLine(member("Sam"), isMe: true) == "You, teen or adult")
        #expect(aboutLine(member("Sam", isVegetarian: true), isMe: true) == "You, teen or adult, vegetarian")
        #expect(aboutLine(member("Alex"), isMe: false) == "Teen or adult")
        #expect(aboutLine(member("Alex", isVegetarian: true), isMe: false) == "Teen or adult, vegetarian")
        #expect(aboutLine(member("Leo", age: .y), isMe: false) == "Age 4 to 6")
        #expect(aboutLine(member("Mia", age: .t, isVegetarian: true), isMe: false) == "Toddler, vegetarian")
    }

    @Test func voiceOverHearsEverythingInOne() {
        #expect(placeDescription(member("Leo", age: .y, allergies: [.nuts]), isMe: false)
            == "Leo, age 4 to 6, allergies: nuts")
        #expect(placeDescription(member("Noah", age: .o, allergies: [.gluten, .sesame]), isMe: false)
            == "Noah, age 11 to 14, allergies: gluten, sesame")
        #expect(placeDescription(member("Sam"), isMe: true) == "Sam, you, teen or adult, no allergies")
        #expect(placeDescription(member("Alex", isVegetarian: true), isMe: false)
            == "Alex, teen or adult, vegetarian, no allergies")
        #expect(placeDescription(member("Leo", age: .y, allergies: nil), isMe: false)
            == "Leo, age 4 to 6, allergies not read")
    }
}

/// The list, at the largest text size, in every width a sheet or a card gives it. The narrowest is on the
/// smallest iPhone with Display Zoom.
@MainActor
struct FamilyRowTests {
    /// Each of these is one word, so on two lines it is broken.
    @Test(arguments: Allergen.allCases)
    func noWordIsEverBroken(allergy: Allergen) throws {
        let mia = member("Mia", age: .t, allergies: [allergy])
        for width in stride(from: 280.0, through: 600, by: 2) {
            let lines = try lines(of: mia, isMe: false, width: width)
            #expect(lines == ["letter": 1, "name": 1, "about": 1, "allergies": 1], "\(allergy.label) in \(width)")
        }
    }

    /// On as many lines as it has words, at the most.
    @Test func everyAllergyIsWhole() throws {
        let sam = member("Sam", allergies: Allergen.allCases)
        let unread = member("Sam", allergies: nil)
        for width in stride(from: 280.0, through: 600, by: 4) {
            let (all, none) = try (lines(of: sam, isMe: true, width: width), lines(of: unread, isMe: true, width: width))
            #expect(try #require(all["allergies"]) <= 7, "All seven in \(width)")
            #expect(try #require(none["allergies"]) <= 3, "Not read in \(width)")
        }
    }

    /// How many lines each of its texts takes. What it only measures with comes after them.
    private func lines(of member: MemberSummary, isMe: Bool, width: CGFloat) throws -> [String: Int] {
        final class Found { var lines: [Int] = [] }
        let found = Found()
        let row = FamilyRow(member: member, index: 0, isMe: isMe)
            .frame(width: width)
            .backgroundPreferenceValue(Text.LayoutKey.self) { texts in
                let _ = found.lines = texts.map(\.layout.count)
                Color.clear
            }
            .environment(\.dynamicTypeSize, .accessibility5)
        _ = try #require(ImageRenderer(content: row).uiImage)
        let names = ["letter", "name"] + (isMe ? ["you"] : []) + ["about", "allergies"]
        try #require(found.lines.count >= names.count)
        return Dictionary(uniqueKeysWithValues: zip(names, found.lines))
    }
}

/// The Family tab's table as it is laid out, with real places on it.
@MainActor
struct FamilyTabTableTests {
    /// What a tab leaves on the smallest iPhone with Display Zoom, the smallest without, a usual one and
    /// a large one, then an iPad upright and on its side, with a sidebar and without. Last, what is left
    /// beside a sidebar in the narrowest window that has one.
    nonisolated private static let windows = [
        CGSize(width: 320, height: 465), CGSize(width: 375, height: 564), CGSize(width: 402, height: 729),
        CGSize(width: 430, height: 787), CGSize(width: 834, height: 1166), CGSize(width: 1210, height: 790),
        CGSize(width: 600, height: 700), CGSize(width: 640, height: 700), CGSize(width: 745, height: 700),
    ]

    private func room(_ window: CGSize) -> SetupRoom {
        SetupRoom(inside: window, safeArea: EdgeInsets(), isFamilyTab: true)
    }

    @Test func onAnIPadTheCardIsAlwaysUnderTheTable() {
        for window in [CGSize(width: 1210, height: 834), CGSize(width: 834, height: 1210)] {
            #expect(room(window).shape == .cardUnder)
            #expect(room(window).tableWidth == window.width)
        }
        #expect(room(CGSize(width: 402, height: 874)).shape == .sheet)
        // Setup's is still beside it.
        #expect(SetupRoom(inside: CGSize(width: 1210, height: 834), safeArea: EdgeInsets()).shape == .cardBeside)
    }

    /// The same plates as in setup, whatever the page says under them.
    @Test(arguments: windows, [1, 4, 5, 9])
    func thePlatesAreTheSizeTheyAreInSetup(window: CGSize, count: Int) {
        let setup = SetupRoom(inside: window, safeArea: EdgeInsets())
        guard setup.shape != .cardBeside else { return }
        #expect(room(window).placeSizes(for: count, on: .family) == setup.placeSizes(for: count, on: .family))
    }

    /// Everyone with all seven, which is the most a label can say, or with the least there is.
    @Test(arguments: windows, [DynamicTypeSize.large, .xxxLarge])
    func nobodyMeetsAnyoneOrTheDish(window: CGSize, typeSize: DynamicTypeSize) throws {
        for count in 1...12 {
            for allergies in [Allergen.allCases, [], nil] {
                let people = (0..<count).map {
                    member(
                        $0 == 1 ? "Mum and Dad" : "Sam", position: $0,
                        allergies: $0 % 3 == 2 ? [] : allergies, isVegetarian: $0 % 2 == 0
                    )
                }
                guard let laid = try lay(people, in: window, typeSize: typeSize) else { continue }
                try #require(laid.frames.count == count + 1)
                for (index, frame) in laid.frames.enumerated() {
                    let which = "Number \(index) of \(count)"
                    #expect(frame.minX >= 7.5 && frame.maxX <= window.width - 7.5, "\(which) is at the edge")
                    #expect(frame.minY >= 0 && frame.maxY <= laid.height, "\(which) is off the table")
                    // Or its widest word would be broken.
                    #expect(index == count || frame.width >= laid.widestWord - 0.5, "\(which) is too narrow")
                    for other in laid.frames.indices.dropFirst(index + 1) {
                        #expect(
                            !frame.insetBy(dx: 0, dy: -11.5).intersects(laid.frames[other]),
                            "\(which) is too close to number \(other)"
                        )
                    }
                }
            }
        }
    }

    /// So the rest of these say something: nobody goes into a list for want of allergies to spare.
    @Test(arguments: [CGSize(width: 375, height: 564), CGSize(width: 402, height: 729)])
    func aPhoneHasRoomForEveryAllergy(window: CGSize) throws {
        for count in [4, 9] {
            let people = (0..<count).map { member("Grandma", position: $0, allergies: Allergen.allCases) }
            #expect(try lay(people, in: window, typeSize: .large) != nil, "\(count) are in a list")
        }
    }

    @Test func aNameTooWideForAPlaceHasNoRoom() throws {
        let people = [member("Sam"), member("Christopherson", position: 1)]
        #expect(try lay(people, in: CGSize(width: 402, height: 729), typeSize: .large) == nil)
        #expect(try lay(people, in: CGSize(width: 834, height: 1166), typeSize: .large) != nil)
    }

    /// So a sidebar never costs them their table.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge])
    func thereIsRoomBesideASidebar(typeSize: DynamicTypeSize) throws {
        for count in [4, 9] {
            let people = (0..<count).map { member("Christopherson", position: $0, allergies: Allergen.allCases) }
            #expect(try lay(people, in: CGSize(width: 745, height: 700), typeSize: typeSize) != nil, "\(count)")
        }
    }

    private final class Frames { var all: [Int: CGRect] = [:] }

    /// Where everyone is, and then the dish, on the shortest table there can be. Nil when they are in a list.
    private func lay(
        _ people: [MemberSummary], in window: CGSize, typeSize: DynamicTypeSize
    ) throws -> (frames: [CGRect], height: CGFloat, widestWord: CGFloat)? {
        let room = room(window)
        var widestWords: [SetupPlace.Lettering: CGFloat] = [:]
        for lettering in SetupPlace.Lettering.allCases {
            let found = Frames()
            try draw(
                FamilyPlace.WidestWord(people: people, myMemberID: people[0].id, lettering: lettering)
                    .background { report(0, to: found) },
                typeSize: typeSize
            )
            widestWords[lettering] = try #require(found.all[0]).width
        }
        guard let size = room.placeSize(for: people.count, on: .family, widestWords: widestWords),
              let widestWord = widestWords[size.lettering] else { return nil }
        let found = Frames()
        let height = try draw(
            FamilyTable(
                count: people.count, size: size, widestWord: widestWord,
                spread: room.spread(for: people.count, on: .family), top: 0
            ) {
                Color.clear
                    .frame(width: size.dish, height: size.dish)
                    .background { report(people.count, to: found) }
                    .onTable(.middle, circle: size.dish)
                ForEach(Array(zip(people, Seating.seats(for: people.count)).enumerated()), id: \.offset) { index, place in
                    FamilyPlace(member: place.0, index: index, isMe: index == 0, size: size)
                        .background { report(index, to: found) }
                        .onTable(.seat(place.1), circle: size.rim)
                }
            }
            .frame(width: room.tableWidth),
            typeSize: typeSize
        )
        return (found.all.sorted { $0.key < $1.key }.map(\.value), height, widestWord)
    }

    /// Lays it out there and then, with no window. Gives its height.
    @discardableResult
    private func draw(_ view: some View, typeSize: DynamicTypeSize) throws -> CGFloat {
        let whole = view
            .coordinateSpace(.named("table"))
            .environment(\.dynamicTypeSize, typeSize)
        return try #require(ImageRenderer(content: whole).uiImage).size.height
    }

    private func report(_ index: Int, to found: Frames) -> some View {
        GeometryReader { space in
            let _ = found.all[index] = space.frame(in: .named("table"))
            Color.clear
        }
    }
}
