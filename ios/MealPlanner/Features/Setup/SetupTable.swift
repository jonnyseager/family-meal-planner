import SwiftUI

/// What is on the table for each step: people, dishes and "Add a person", all in one container and
/// each with an identity of its own, so that they slide from step to step.
struct SetupTable: View {
    let model: SetupModel
    let room: SetupRoom
    /// People are in a list on the sheet, and the table is a strip with dishes only.
    let isList: Bool
    /// Of everyone's place.
    let size: SetupPlace.Size
    let widestWord: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What each thing on the table goes by, from step to step. Things that go by the same id are one
    /// view, which slides.
    struct Identities {
        let step: SetupStep
        let openPerson: DraftPerson.ID?
        let isList: Bool
        let isCard: Bool
        let reduceMotion: Bool

        /// Beside a card the family stays where it is.
        func of(_ person: DraftPerson.ID) -> String {
            let name = person.uuidString
            return reduceMotion && !isCard ? name + laidForThisStep : name
        }

        /// Beside a card a dish is a meal to choose, or what everyone sits round, or above a list.
        /// It stays where it is between two steps that have it as the same one.
        func of(_ dish: Dish) -> String {
            let name = dish.rawValue
            guard reduceMotion else { return name }
            guard isCard else { return name + laidForThisStep }
            return name + (isList ? " above a list" : step == .together ? " to choose" : " in the middle")
        }

        /// With Reduce Motion something laid for another step is another view, so it fades in where
        /// it lies instead of sliding there.
        private var laidForThisStep: String { " \(step) \(openPerson?.uuidString ?? "")" }
    }

    private struct Laid<Thing>: Identifiable {
        let id: String
        let thing: Thing
        let spot: TableSpot
    }

    private struct TableDish {
        let dish: Dish
        let diameter: CGFloat
        /// On the step that asks which meals are eaten together, the one it stands for.
        var meal: Meal?
    }

    private struct TablePlace {
        let person: DraftPerson
        let size: SetupPlace.Size
        /// The person whose details are on the sheet, on their own above it.
        var isOnlyOne = false
    }

    var body: some View {
        let people = model.draft.people
        let isCrowd = Seating.isCrowd(people.count)
        FamilyTable(
            count: people.count, size: size, widestWord: widestWord,
            spread: room.spread(for: people.count, on: model.step), top: room.barHeight
        ) {
            ForEach(dishes) { laid in
                dish(laid.thing)
                    .onTable(laid.spot, circle: laid.thing.diameter)
            }
            ForEach(seated) { laid in
                place(laid.thing, index: people.firstIndex { $0.id == laid.thing.person.id } ?? 0)
                    .onTable(laid.spot, circle: laid.thing.size.rim)
            }
            if canTapPlaces, model.step == .family {
                addPlace(size: size, isCrowd: isCrowd)
                    .onTable(
                        Seating.addSeat(for: people.count).map(TableSpot.seat) ?? .underMiddle,
                        circle: AddPlace.diameter(size: size, isCrowd: isCrowd)
                    )
            }
        }
        .mask { clockFade }
    }

    // MARK: What each step lays

    private var dishes: [Laid<TableDish>] {
        if isList { return strip }
        if isPersonOnSheet {
            return [
                lay(.bolognese, 160 * room.scale, .at(room.point(352, 128))),
                lay(.porridge, 116 * room.scale, .at(room.point(18, 160))),
            ]
        }
        if model.step == .together {
            return Meal.allCases.map { meal in
                let place = room.place(of: meal)
                return Laid(
                    id: identities.of(meal.dish),
                    thing: TableDish(dish: meal.dish, diameter: place.diameter, meal: meal), spot: place.spot
                )
            }
        }
        if showsPeople { return [lay(middleDish, size.dish, .middle)] }
        return switch model.step {
        case .snacks:
            [
                lay(.bolognese, 176 * room.scale, .at(room.point(14, 196))),
                lay(.sandwich, 172 * room.scale, .at(room.point(204, 226))),
                lay(.porridge, 142 * room.scale, .at(room.point(378, 190))),
            ]
        case .shop:
            [
                lay(.traybake, 236 * room.scale, .at(room.point(86, 214))),
                lay(.porridge, 150 * room.scale, .at(room.point(322, 170))),
            ]
        // With too many people for their places, only what they sit round.
        case .budget: [lay(middleDish, size.dish, .middle)]
        case .confirm:
            [
                lay(.bolognese, 160 * room.scale, .at(room.point(70, 172))),
                lay(.porridge, 112 * room.scale, .at(room.point(236, 148))),
                lay(.sandwich, 130 * room.scale, .at(room.point(356, 200))),
            ]
        // These have people, or meals to choose, or a strip.
        case .family, .together, .lunch: []
        }
    }

    /// What everyone sits round.
    private var middleDish: Dish {
        switch model.step {
        case .lunch: .sandwich
        case .shop, .budget: .traybake
        case .family, .together, .snacks, .confirm: .bolognese
        }
    }

    /// Above a list. On an iPhone they start under the clock.
    private var strip: [Laid<TableDish>] {
        switch room.shape {
        case .sheet:
            [
                lay(.bolognese, 200 * room.scale, .at(room.point(306, 84))),
                lay(.sandwich, 140 * room.scale, .at(room.point(78, 118))),
            ]
        case .cardBeside:
            room.dishesBesideCard.map { lay($0.dish, $0.diameter, .at($0.centre)) }
        case .cardUnder:
            SetupRoom.dishesAboveCard.map { lay($0.dish, $0.diameter, .at($0.centre)) }
        }
    }

    /// Everyone in their seat, or the one person whose details are open, or nobody.
    private var seated: [Laid<TablePlace>] {
        let people = model.draft.people
        if isPersonOnSheet, !isList {
            return people.filter { $0.id == model.openPersonID }.map { person in
                Laid(
                    id: identities.of(person.id),
                    thing: TablePlace(person: person, size: room.openPlace.size, isOnlyOne: true),
                    spot: room.openPlace.spot
                )
            }
        }
        guard showsPeople else { return [] }
        return zip(people, Seating.seats(for: people.count)).map { person, seat in
            Laid(id: identities.of(person.id), thing: TablePlace(person: person, size: size), spot: .seat(seat))
        }
    }

    /// Whether this step has everyone round the table, or in a list when they don't fit there. A card
    /// leaves them room to stay for every step but Meals together. A sheet has them only where the
    /// step is about them.
    static func seatsFamily(on step: SetupStep, isPersonOpen: Bool, isCard: Bool) -> Bool {
        isCard ? step != .together : canTapPlaces(on: step, isPersonOpen: isPersonOpen)
    }

    /// Elsewhere places are decoration.
    private static func canTapPlaces(on step: SetupStep, isPersonOpen: Bool) -> Bool {
        (step == .family || step == .lunch) && !isPersonOpen
    }

    private var isPersonOpen: Bool { model.openPersonID != nil }
    /// A card leaves the family where they are.
    private var isPersonOnSheet: Bool { isPersonOpen && !room.isCard }

    private var showsPeople: Bool {
        guard !isList else { return false }
        if Self.seatsFamily(on: model.step, isPersonOpen: isPersonOpen, isCard: room.isCard) { return true }
        // On a sheet the budget has them for company, so without room for them all there are none.
        return model.step == .budget && !Seating.isCrowd(model.draft.people.count)
            && FamilyTable.hasRoom(for: widestWord, size: size, across: room.tableWidth)
    }

    private var canTapPlaces: Bool {
        !isList && Self.canTapPlaces(on: model.step, isPersonOpen: isPersonOpen)
    }

    private func lay(_ dish: Dish, _ diameter: CGFloat, _ spot: TableSpot) -> Laid<TableDish> {
        Laid(id: identities.of(dish), thing: TableDish(dish: dish, diameter: diameter), spot: spot)
    }

    private var identities: Identities {
        Identities(
            step: model.step, openPerson: model.openPersonID, isList: isList, isCard: room.isCard,
            reduceMotion: reduceMotion
        )
    }

    // MARK: How each is drawn

    /// Every dish is the same kind of view, so that one that is a meal slides on to the next step.
    private func dish(_ dish: TableDish) -> some View {
        let isChosen = dish.meal.map { model.draft.together[keyPath: $0.isTogether] }
        return Button {
            guard let meal = dish.meal else { return }
            model.draft.together[keyPath: meal.isTogether].toggle()
            Haptics.tap()
        } label: {
            MealPlate(
                dish: dish.dish, diameter: dish.diameter, name: dish.meal?.name, isChosen: isChosen,
                lettering: room.lettering, width: dish.meal.map { room.place(of: $0).width }
            )
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(dish.meal?.name ?? "")
        .accessibilityAddTraits(isChosen == true ? .isSelected : [])
        .allowsHitTesting(dish.meal != nil)
        .accessibilityHidden(dish.meal == nil)
        .accessibilitySortPriority(ReadingOrder.table)
        .modifier(FadesInPlace())
    }

    private func place(_ place: TablePlace, index: Int) -> some View {
        let person = place.person
        let isOut = model.step == .lunch ? person.lunchAway : nil
        return Button {
            guard isOut != nil else { return model.openPerson(person.id) }
            model.edit(person.id) { $0.lunchAway.toggle() }
            Haptics.tap()
        } label: {
            SetupPlace(
                person: person, index: index, tag: showsTags && !place.isOnlyOne ? .family(person) : nil,
                size: place.size, isBeingNamed: place.isOnlyOne, isOut: isOut
            )
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(isOut == nil ? placeDescription(person) : SetupPlace.name(of: person))
        .accessibilityValue(isOut == true ? LunchStep.out : "")
        .accessibilityAddTraits(isOut == true ? .isSelected : [])
        .allowsHitTesting(canTapPlaces)
        .accessibilityHidden(!canTapPlaces)
        .accessibilitySortPriority(ReadingOrder.table)
        // A seat has a width to give it. A point on the table does not.
        .frame(width: place.isOnlyOne ? room.openPlace.width : nil)
        .modifier(FadesInPlace())
    }

    /// Who has which allergy is for the steps that are about it.
    private var showsTags: Bool { model.step == .family || model.step == .confirm }

    private func addPlace(size: SetupPlace.Size, isCrowd: Bool) -> some View {
        Button {
            model.addPerson()
        } label: {
            AddPlace(size: size, isCrowd: isCrowd)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Add a person")
        .accessibilitySortPriority(ReadingOrder.addPerson)
        .modifier(FadesInPlace())
    }

    /// Dishes that start under the clock leave it readable. It scrolls with them, so it is wider
    /// than the table by more than any shadow or half a dish. An open person's plate starts just
    /// below the clock, and is not faded.
    private var clockFade: some View {
        let clock = room.safeArea.top
        return VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.15), .black], startPoint: .top, endPoint: .bottom)
                .frame(height: clock + (isList ? 16 : 0))
            Color.black
        }
        .padding(EdgeInsets(top: -clock, leading: -300, bottom: -300, trailing: -300))
    }
}

extension SetupRoom {
    /// Where someone whose details are open on a sheet has their place: above it, between two dishes
    /// and no wider than that. The sheet covers neither their plate nor their name.
    var openPlace: (size: SetupPlace.Size, spot: TableSpot, width: CGFloat) {
        (placeSizes(for: 1, on: .family)[0], .at(point(196.5, 110), staysClear: true), 172 * scale)
    }

    /// A dish to choose, large enough for its name to stay above the plate below it.
    struct MealPlace {
        let diameter: CGFloat
        let spot: TableSpot
        /// For its name, and to tap. Two are side by side.
        let width: CGFloat
    }

    /// What the card under the meals takes of the window's height, with the space above and below it.
    /// The card itself is 286 tall on an upright iPad in the usual text size.
    private static let mealsCardHeight: CGFloat = 360

    /// Where a meal is on the table. The sheet covers neither the dish nor its name.
    func place(of meal: Meal) -> MealPlace {
        let (x, y, diameter): (CGFloat, CGFloat, CGFloat) = switch meal {
        case .breakfast: (102, 186, 142)
        case .lunch: (291, 186, 142)
        case .dinner: (196.5, 424, 206)
        }
        let apart: CGFloat = 291 - 102
        guard isCard else {
            return MealPlace(
                diameter: diameter * scale, spot: .at(point(x, y), staysClear: true),
                width: max(apart / 393 * screen.width - Space.s, diameter * scale)
            )
        }
        // There is no picture of them beside a card. As on an iPhone, but as large as there is room
        // for in the middle of what the card leaves.
        let height = shape == .cardBeside ? inside.height : inside.height - Self.mealsCardHeight
        // On the picture, from Breakfast's ring to Dinner's name.
        let (top, bottom): (CGFloat, CGFloat) = (110, 569)
        let scale = min(max(min(tableWidth / 393, (height - 2 * Space.xl) / (bottom - top)), 0.9), 1.5)
        let centre = CGPoint(
            x: (x - 196.5) * scale,
            y: max(height / 2, Space.xl + (bottom - top) / 2 * scale) + (y - (top + bottom) / 2) * scale
        )
        return MealPlace(
            diameter: diameter * scale, spot: .at(centre, staysClear: true),
            width: max(apart * scale - Space.s, diameter * scale)
        )
    }

    /// What is on the table beside a card when everyone is in a list. In a small window the dishes are
    /// smaller, so that neither is off the edge, under the card or on the other one.
    var dishesBesideCard: [(dish: Dish, diameter: CGFloat, centre: CGPoint)] {
        let scale = min(1, tableWidth / 470, inside.height / 700)
        return [
            (.bolognese, 330 * scale, CGPoint(x: 70 * scale, y: inside.height * 0.38)),
            (.sandwich, 230 * scale, CGPoint(x: -110 * scale, y: inside.height * 0.7)),
        ]
    }

    /// What is above a card when everyone is in a list on it.
    static let dishesAboveCard: [(dish: Dish, diameter: CGFloat, centre: CGPoint)] = [
        (.bolognese, 260, CGPoint(x: 140, y: 150)),
        (.sandwich, 190, CGPoint(x: -130, y: 170)),
    ]

    /// Whether every meal is on the table as a whole, with none of it off an edge or under a card, and
    /// no name on the plate below it. A name is inside the width it has, and a tick inside its ring's.
    func hasRoomForMeals(nameHeight: CGFloat) -> Bool {
        let (breakfast, dinner) = (place(of: .breakfast), place(of: .dinner))
        if case (.at(let above, _), .at(let below, _)) = (breakfast.spot, dinner.spot) {
            let name = above.y + breakfast.diameter / 2 + MealPlate.nameGap(diameter: breakfast.diameter) + nameHeight
            guard name + 2 <= below.y - dinner.diameter / 2 - MealPlate.ring else { return false }
        }
        return Meal.allCases.allSatisfy { meal in
            let place = place(of: meal)
            guard case .at(let centre, _) = place.spot else { return true }
            let width = max(place.width, place.diameter + 2 * MealPlate.ring)
            return abs(centre.x) + width / 2 <= tableWidth / 2
        }
    }

    /// Of the names on the table.
    var lettering: SetupPlace.Lettering { placeSizes(for: 1, on: .family)[0].lettering }
}

/// What VoiceOver reads first, highest first, in setup and on the Family tab. The words and buttons on
/// the sheet or card come last, at 0. Left to itself it reads across a table and the card beside it, and
/// comes to "Add a person" before the fourth of four people.
enum ReadingOrder {
    static let title = 4.0
    static let barOnCloth = 3.0
    static let menu = 3.0
    static let note = 2.5
    static let table = 2.0
    /// In family order.
    static func place(_ index: Int) -> Double { table - Double(index) / 100 }
    static let addPerson = 1.0
}

/// Comes and goes by fading where it lies. With Reduce Motion it is also moved straight to a new
/// place, even by a change that fades something else, or by the tap that moves it: a button lights up
/// again with an animation of its own, which would take where it is along.
private struct FadesInPlace: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .geometryGroup()
            .transaction { if reduceMotion { $0.animation = nil } }
            .transition(.opacity)
    }
}
