import SwiftUI

/// Family setup: all seven steps on one screen, so that what is on the table can slide between them.
///
/// To add a step: a view for its words in `words`, where its sheet's top is drawn in `sheetTop`, and
/// what is on the table in `SetupTable`.
struct SetupFlowView: View {
    @State private var model: SetupModel
    /// The window with no keyboard up. Its shape must not change because there is one.
    @State private var measured: SetupRoom?
    /// How wide the widest word is that anyone's place has to hold.
    @State private var widestWord: CGFloat = 0
    /// Everyone as they were when nobody's details were open. A name can change with every key, so
    /// until Done it is these that decide between places and a list, and how large the places are.
    @State private var settledPeople: [DraftPerson]
    /// Their widest word. Measured all the time, as a new text size or window can come at any time.
    @State private var settledWord: CGFloat = 0
    @State private var scroll = ScrollPosition(edge: .top)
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
            let room = measured ?? SetupRoom(inside: space.size, safeArea: space.safeAreaInsets)
            let keyboardIsUp = space.size.height < room.inside.height - 1
            let size = room.placeSize(
                for: model.draft.people.count, widestWord: isPersonOpen ? settledWord : widestWord
            )
            let isStrip = isStrip(isCard: room.isCard, hasRoom: size != nil)
            let drawn = room.height(drawnAt: sheetTop(isStrip: isStrip))
            ScrollView {
                // One tree for all three shapes, with only values changing: an `if` round the
                // sheet's words would lose what was typed as an iPad was turned.
                SetupLayout(room: room, drawn: drawn) {
                    table(room: room, isStrip: isStrip, size: size ?? .small, drawn: drawn)
                    sheet(room: room, isStrip: isStrip, keyboardIsUp: keyboardIsUp)
                }
                .animation(Motion.spring(reduceMotion), value: arrangement)
            }
            .scrollPosition($scroll)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .tableScrolling(to: model.error, startsUnderClock: isStrip || isPersonOpen && !room.isCard)
            .background {
                measure(model.draft.people, in: room) { widestWord = $0 }
                measure(settledPeople, in: room) { settledWord = $0 }
            }
        }
        .background {
            Color.clear
                .onGeometryChange(for: SetupRoom.self) {
                    SetupRoom(inside: $0.size, safeArea: $0.safeAreaInsets)
                } action: { measured = $0 }
                .ignoresSafeArea(.keyboard)
        }
        .onChange(of: isPersonOpen ? nil : model.draft.people) {
            if let people = $1 { settledPeople = people }
        }
        // A new step, or someone's details, is read from the top.
        .onChange(of: [AnyHashable(model.step), AnyHashable(model.openPersonID)]) {
            scroll.scrollTo(edge: .top)
        }
        .tableScene(.setup)
    }

    private var isPersonOpen: Bool { model.openPersonID != nil }

    private var arrangement: Arrangement {
        Arrangement(step: model.step, open: model.openPersonID, people: model.draft.people.map(\.id))
    }

    private func measure(
        _ people: [DraftPerson], in room: SetupRoom, action: @escaping (CGFloat) -> Void
    ) -> some View {
        SetupPlace.WidestWord(people: people, size: room.placeSizes(for: model.draft.people.count)[0])
            .hidden()
            .onGeometryChange(for: CGFloat.self, of: \.size.width, action: action)
    }

    // MARK: The table

    private func table(room: SetupRoom, isStrip: Bool, size: SetupPlace.Size, drawn: CGFloat) -> some View {
        SetupTable(
            model: model,
            room: room,
            isList: isStrip,
            size: size,
            widestWord: widestWord,
            // On a card the bar is with the words.
            top: room.isCard ? Space.xl : SetupBar.top + SetupBar.height + Space.s
        )
        // A strip is as tall as it is drawn. There are no people on it for the sheet to press on.
        .frame(minHeight: isStrip ? (room.isCard ? 300 : drawn) : nil)
        .overlay(alignment: .top) {
            if !room.isCard, !isPersonOpen {
                SetupBar(step: model.step, isOnCloth: true, isLocked: model.isLocked) { model.back() }
                    .padding(.horizontal, 20)
                    .padding(.top, SetupBar.top)
            }
        }
    }

    /// Dishes only. At the accessibility text sizes that is every step, and otherwise a step with
    /// everyone round the table when a word of someone's name is too wide for a place there.
    private func isStrip(isCard: Bool, hasRoom: Bool) -> Bool {
        if typeSize.isAccessibilitySize { return true }
        return !hasRoom && SetupTable.seatsFamily(on: model.step, isPersonOpen: isPersonOpen, isCard: isCard)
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
        // The home indicator is room enough, when there is one and no keyboard over it.
        let sheetBottom: CGFloat = room.safeArea.bottom > 0 && !keyboardIsUp ? 0 : 20
        return VStack(alignment: .leading, spacing: 0) {
            // Beside the words, not round them.
            if isCard, !isPersonOpen {
                SetupBar(step: model.step, isOnCloth: false, isLocked: model.isLocked) { model.back() }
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
            PersonDetails(model: model, id: id, isCard: isCard)
        } else {
            switch model.step {
            case .family: FamilyStep(model: model, isList: isList, isCard: isCard)
            case .together: unbuilt("Which meals do you usually eat together?")
            case .lunch: unbuilt("On school and work days, who's out at lunchtime?")
            case .snacks: unbuilt("How many snacks a day?")
            case .shop: unbuilt("Where do you usually do your big shop?")
            case .budget: unbuilt("What's your food budget for the week?")
            case .confirm: unbuilt("Check everyone's allergies")
            }
        }
    }

    private func unbuilt(_ title: String) -> some View {
        UnbuiltStep(title: title, isEnabled: model.canContinue) { model.next() }
    }
}

/// Stands in until the step is built: its title, and the way on.
private struct UnbuiltStep: View {
    let title: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(title, font: .questionRubik)
            Spacer(minLength: Space.xl)
            PrimaryButton("Next", isEnabled: isEnabled, action: action)
        }
    }
}

/// How far through setup, and the way back from the second step on.
struct SetupBar: View {
    /// To look at. "Back" can be tapped above and below it.
    static let height: CGFloat = 26
    static let top = Space.xs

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
            // Out of the way of "Back" in large text.
            .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .trailing : .center)
            .frame(height: Self.height)
            .overlay(alignment: typeSize.isAccessibilitySize && isOnCloth ? .topLeading : .leading) {
                if step != .family { backButton }
            }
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
