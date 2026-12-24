import SwiftUI

/// Family setup: all seven steps on one screen, so that what is on the table can slide between them.
///
/// To add a step: a view for its words in `words`, where its sheet's top is drawn in `sheetTop`, and
/// what is on the table in `SetupTable`.
struct SetupFlowView: View {
    @State private var model: SetupModel
    /// The window with no keyboard up. Its shape must not change because there is one.
    @State private var measured: SetupRoom?
    /// How wide the widest word is that anyone's place has to hold, in each lettering.
    @State private var widestWords: [SetupPlace.Lettering: CGFloat] = [:]
    /// Everyone as they were when nobody's details were open. A name can change with every key, so
    /// until Done the table goes by these: nobody goes into a list, and no plate moves to the side.
    /// The name being typed goes on to another line.
    @State private var settledPeople: [DraftPerson]
    /// Their widest word. Measured all the time, as a new text size or window can come at any time.
    @State private var settledWords: [SetupPlace.Lettering: CGFloat] = [:]
    @State private var scroll = ScrollPosition(edge: .top)
    /// What 100 points of a meal's name come to in this text size.
    @ScaledMetric(relativeTo: .title) private var scaledHundred: CGFloat = 100
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(app: AppModel) {
        self.init(model: SetupModel(app: app))
    }

    init(model: SetupModel) {
        _model = State(initialValue: model)
        _settledPeople = State(initialValue: model.draft.people)
    }

    /// What a change of is animated. Not the window: a new shape is simply there.
    private struct Arrangement: Equatable {
        let step: SetupStep
        let open: DraftPerson.ID?
        let people: [DraftPerson.ID]
    }

    var body: some View {
        GeometryReader { space in
            let room = measured ?? SetupRoom(space)
            let keyboardIsUp = space.size.height < room.inside.height - 1
            let count = model.draft.people.count
            let words = isPersonOpen ? settledWords : widestWords
            let size = room.placeSize(for: count, on: model.step, widestWords: words)
            let isStrip = isStrip(room: room, hasPlaces: size != nil)
            let drawn = room.height(drawnAt: sheetTop(isStrip: isStrip))
            ScrollView {
                // One tree for all three shapes, with only values changing: an `if` round the
                // sheet's words would lose what was typed as an iPad was turned.
                SetupLayout(room: room, drawn: drawn) {
                    table(
                        room: room, isStrip: isStrip, size: size ?? room.placeSizes(for: count, on: model.step)[0],
                        widestWords: words, drawn: drawn
                    )
                    sheet(room: room, isStrip: isStrip, keyboardIsUp: keyboardIsUp)
                }
                .animation(Motion.spring(reduceMotion), value: arrangement)
            }
            .scrollPosition($scroll)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .tableScrolling(to: model.error, startsUnderClock: isStrip || isPersonOpen && !room.isCard)
            .background {
                measure(model.draft.people) { widestWords[$0] = $1 }
                measure(settledPeople) { settledWords[$0] = $1 }
            }
        }
        .background {
            Color.clear
                .onGeometryChange(for: SetupRoom.self) { SetupRoom($0) } action: { measured = $0 }
                .ignoresSafeArea(.keyboard)
        }
        .onChange(of: isPersonOpen ? nil : model.draft.people) {
            if let people = $1 { settledPeople = people }
        }
        // A new step, or someone's details, is read from the top.
        .onChange(of: place) { scroll.scrollTo(edge: .top) }
        .tableScene(.setup)
        .modifier(DoubleTapGuard(place: place))
    }

    /// The step, and whose details are open.
    private var place: [AnyHashable] { [model.step, model.openPersonID] }

    private var isPersonOpen: Bool { model.openPersonID != nil }

    private var arrangement: Arrangement {
        Arrangement(step: model.step, open: model.openPersonID, people: model.draft.people.map(\.id))
    }

    /// How wide their widest word is in each lettering, now and whenever it changes.
    private func measure(
        _ people: [DraftPerson], action: @escaping (SetupPlace.Lettering, CGFloat) -> Void
    ) -> some View {
        ForEach(SetupPlace.Lettering.allCases, id: \.self) { lettering in
            SetupPlace.WidestWord(people: people, lettering: lettering)
                .hidden()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { action(lettering, $0) }
        }
    }

    // MARK: The table

    private func table(
        room: SetupRoom, isStrip: Bool, size: SetupPlace.Size, widestWords: [SetupPlace.Lettering: CGFloat],
        drawn: CGFloat
    ) -> some View {
        SetupTable(
            model: model,
            room: room,
            isList: isStrip,
            size: size,
            widestWord: widestWords[size.lettering] ?? 0
        )
        // A strip is as tall as it is drawn. There are no people on it for the sheet to press on.
        .frame(minHeight: isStrip ? (room.isCard ? 300 : drawn) : nil)
        .overlay(alignment: .top) {
            if !room.isCard, !isPersonOpen {
                SetupBar(step: model.step, isOnCloth: true, isLocked: model.isLocked) { model.back() }
                    .onTheCloth(of: room)
            }
        }
    }

    /// Dishes only. At the accessibility text sizes that is every step. Otherwise it is a step with
    /// everyone round the table when a word of someone's name is too wide for a place there, and the
    /// meals when the window or a card leaves too little room for all three.
    private func isStrip(room: SetupRoom, hasPlaces: Bool) -> Bool {
        if typeSize.isAccessibilitySize { return true }
        if model.step == .together {
            return !room.hasRoomForMeals(nameHeight: MealPlate.nameHeight(room.lettering) * scaledHundred / 100)
        }
        return !hasPlaces
            && SetupTable.seatsFamily(on: model.step, isPersonOpen: isPersonOpen, isCard: room.isCard)
    }

    // MARK: The sheet

    /// Where the sheet's top is drawn, on an iPhone 852 tall.
    private func sheetTop(isStrip: Bool) -> CGFloat {
        if isStrip { return 160 }
        if isPersonOpen { return 196 }
        return switch model.step {
        case .family: 578
        case .together: 590
        case .lunch: 556
        case .snacks: 348
        case .shop: 308
        case .budget: 440
        case .confirm: 244
        }
    }

    private func sheet(room: SetupRoom, isStrip: Bool, keyboardIsUp: Bool) -> some View {
        let isCard = room.isCard
        let sheetBottom = TableLayout.sheetBottom(homeIndicator: room.safeArea.bottom, keyboardIsUp: keyboardIsUp)
        return VStack(alignment: .leading, spacing: 0) {
            // Beside the words, not round them.
            if isCard, !isPersonOpen {
                SetupBar(step: model.step, isOnCloth: false, isLocked: model.isLocked) { model.back() }
                    // The dots' own animation is for the dots, not for where the card has them.
                    .geometryGroup()
                    .padding(.bottom, 22)
            }
            words(isList: isStrip, isCard: isCard)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, isCard ? Space.xxl : 20)
        .padding(.top, isCard ? 30 : Space.xl)
        .padding(.bottom, isCard ? Space.xxl : sheetBottom)
        .tableSheet(isCard: isCard)
        // With Reduce Motion the sheet is moved straight there.
        .transaction { if reduceMotion { $0.animation = nil } }
    }

    @ViewBuilder
    private func words(isList: Bool, isCard: Bool) -> some View {
        if let id = model.openPersonID {
            // Nothing of one person's, such as where the keyboard is, is kept for the next.
            PersonDetails(model: model, id: id, isCard: isCard)
                .id(id)
        } else {
            switch model.step {
            case .family: FamilyStep(model: model, isList: isList, isCard: isCard)
            case .together: MealsStep(model: model, isList: isList)
            case .lunch: LunchStep(model: model, isList: isList)
            case .snacks: SnacksStep(model: model)
            case .shop: ShopStep(model: model)
            case .budget: BudgetStep(model: model)
            case .confirm: AllergyCheckStep(model: model)
            }
        }
    }
}

/// Ignores touches for a moment after `place` changes. Something else is under the finger by then, and
/// the second touch of a double tap would choose it unseen: an allergy, or the switch that says everyone's
/// have been checked. What VoiceOver or a keyboard activates doesn't go by touch, so that still works.
struct DoubleTapGuard: ViewModifier {
    /// Longer than there is between the touches of a double tap.
    static let pause = Duration.milliseconds(400)

    let place: [AnyHashable]
    /// Tests make it long, to see it start again.
    var pause = Self.pause
    /// How many changes there have been, and the last one that is over.
    @State private var change = 0
    @State private var settled = 0

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(settled == change)
            .onChange(of: place) { change += 1 }
            // Another change starts it again. So does coming back to a screen that had gone.
            .task(id: change) {
                let waitedFor = change
                try? await Task.sleep(for: pause)
                if !Task.isCancelled { settled = waitedFor }
            }
    }
}

/// How far through setup, and the way back from the second step on.
struct SetupBar: View {
    /// To look at. "Back" can be tapped above and below it.
    nonisolated static let height: CGFloat = 26
    nonisolated static let top = Space.xs

    let step: SetupStep
    /// In pills, to be read on the cloth.
    let isOnCloth: Bool
    /// Nothing can be changed, so there is no way back either.
    let isLocked: Bool
    let back: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        StepDots(count: SetupStep.allCases.count, current: step.rawValue + 1)
            .padding(.horizontal, isOnCloth ? Space.m : 0)
            .frame(height: Self.height)
            .background(isOnCloth ? Palette.background : .clear, in: .capsule)
            // Each has its own. On the whole bar it would stretch the dots over "Back" for VoiceOver.
            .accessibilitySortPriority(readingPriority)
            // Out of the way of "Back" in large text.
            .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .trailing : .center)
            .frame(height: Self.height)
            .overlay(alignment: typeSize.isAccessibilitySize && isOnCloth ? .topLeading : .leading) {
                if step != .family { backButton.accessibilitySortPriority(readingPriority) }
            }
    }

    /// Before the table when it is on it. On a card it is read with the words.
    private var readingPriority: Double { isOnCloth ? ReadingOrder.barOnCloth : 0 }

    /// In from the sides, and clear of the window's own buttons.
    func onTheCloth(of room: SetupRoom) -> some View {
        padding(.horizontal, 20)
            .padding(.leading, room.windowButtons)
            .padding(.top, Self.top)
    }

    private var backButton: some View {
        Button(action: back) {
            Text("Back")
                .font(.bodyText)
                .underline()
                .foregroundStyle(isLocked ? Palette.mute : Palette.brand)
                .fixedSize()
                .padding(.horizontal, isOnCloth ? Space.m : 0)
                .frame(minHeight: Self.height)
                .background(isOnCloth ? Palette.background : .clear, in: .capsule)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(isLocked)
        // Leaves room for the dots beside it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}
