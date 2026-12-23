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
    /// The room the bar above takes.
    let top: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Laid<Thing>: Identifiable {
        let id: String
        let thing: Thing
        let spot: TableSpot
    }

    private struct TableDish {
        let dish: Dish
        let diameter: CGFloat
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
        FamilyTable(count: people.count, size: size, widestWord: widestWord, isCard: room.isCard, top: top) {
            ForEach(dishes) { laid in
                dish(laid.thing)
                    .onTable(laid.spot, circle: laid.thing.diameter)
            }
            ForEach(seated) { laid in
                place(laid.thing, index: people.firstIndex { $0.id == laid.thing.person.id } ?? 0)
                    .onTable(laid.spot, circle: laid.thing.size.rim)
            }
            if canTapPlaces {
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
        // The dishes of the later steps come with those steps.
        return showsPeople ? [lay(.bolognese, size.dish, .middle)] : []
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
            [
                lay(.bolognese, 330, .at(CGPoint(x: 70, y: room.inside.height * 0.38))),
                lay(.sandwich, 230, .at(CGPoint(x: -110, y: room.inside.height * 0.7))),
            ]
        case .cardUnder:
            [
                lay(.bolognese, 260, .at(CGPoint(x: 140, y: 150))),
                lay(.sandwich, 190, .at(CGPoint(x: -130, y: 170))),
            ]
        }
    }

    /// Everyone in their seat, or the one person whose details are open, or nobody.
    private var seated: [Laid<TablePlace>] {
        let people = model.draft.people
        if isPersonOnSheet, !isList {
            return people.filter { $0.id == model.openPersonID }.map { person in
                Laid(
                    id: identity(person.id.uuidString),
                    thing: TablePlace(person: person, size: room.openPlace.size, isOnlyOne: true),
                    spot: room.openPlace.spot
                )
            }
        }
        guard showsPeople else { return [] }
        return zip(people, Seating.seats(for: people.count)).map { person, seat in
            Laid(id: identity(person.id.uuidString), thing: TablePlace(person: person, size: size), spot: .seat(seat))
        }
    }

    /// Whether this step has everyone round the table, where they fit. A card leaves them room to
    /// stay for every step but Meals together. A sheet has them only where the step is about them.
    static func seatsFamily(on step: SetupStep, isPersonOpen: Bool, isCard: Bool) -> Bool {
        isCard ? step != .together : canTapPlaces(on: step, isPersonOpen: isPersonOpen)
    }

    /// Elsewhere places are decoration.
    private static func canTapPlaces(on step: SetupStep, isPersonOpen: Bool) -> Bool {
        step == .family && !isPersonOpen
    }

    private var isPersonOpen: Bool { model.openPersonID != nil }
    /// A card leaves the family where they are.
    private var isPersonOnSheet: Bool { isPersonOpen && !room.isCard }

    private var showsPeople: Bool {
        !isList && Self.seatsFamily(on: model.step, isPersonOpen: isPersonOpen, isCard: room.isCard)
    }

    private var canTapPlaces: Bool {
        !isList && Self.canTapPlaces(on: model.step, isPersonOpen: isPersonOpen)
    }

    private func lay(_ dish: Dish, _ diameter: CGFloat, _ spot: TableSpot) -> Laid<TableDish> {
        Laid(id: identity(dish.rawValue), thing: TableDish(dish: dish, diameter: diameter), spot: spot)
    }

    /// With Reduce Motion something laid for another step is another view, so it fades in where it
    /// lies instead of sliding there. Beside a card the family stays where it is.
    private func identity(_ id: String) -> String {
        guard reduceMotion, !room.isCard else { return id }
        return "\(id) \(model.step) \(model.openPersonID?.uuidString ?? "")"
    }

    // MARK: How each is drawn

    private func dish(_ dish: TableDish) -> some View {
        DishPicture(dish: dish.dish, diameter: dish.diameter)
            .allowsHitTesting(false)
            .modifier(FadesInPlace())
    }

    private func place(_ place: TablePlace, index: Int) -> some View {
        let person = place.person
        return Button {
            model.openPerson(person.id)
        } label: {
            SetupPlace(
                person: person, index: index, tag: place.isOnlyOne ? nil : .family(person), size: place.size,
                isBeingNamed: place.isOnlyOne
            )
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(placeDescription(person))
        .allowsHitTesting(canTapPlaces)
        .accessibilityHidden(!canTapPlaces)
        // A seat has a width to give it. A point on the table does not.
        .frame(width: place.isOnlyOne ? room.openPlace.width : nil)
        .modifier(FadesInPlace())
    }

    private func addPlace(size: SetupPlace.Size, isCrowd: Bool) -> some View {
        Button {
            model.addPerson()
        } label: {
            AddPlace(size: size, isCrowd: isCrowd)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Add a person")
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
}

/// Comes and goes by fading where it lies. With Reduce Motion it is also moved straight to a new
/// place, even by a change that fades something else.
private struct FadesInPlace: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .transaction { if reduceMotion { $0.animation = nil } }
            .transition(.opacity)
    }
}
