import SwiftUI

/// Asks an adult who has just joined which person in the family they are. The one welcome screen
/// with no sheet: the adults are places laid straight on the cloth.
struct WhichIsYouView: View {
    @State private var model: WhichIsYouModel
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The width of the widest word in any adult's name, as it is drawn.
    @State private var widestWord: CGFloat = 0

    init(app: AppModel) {
        _model = State(initialValue: WhichIsYouModel(app: app))
    }

    var body: some View {
        // One container for every state, so that the list is loaded once.
        ZStack {
            if case .failed(let message) = model.list {
                notLoaded(message)
            } else {
                onTheCloth
            }
        }
        .task {
            await model.load()
            announceFailure()
        }
    }

    private func notLoaded(_ message: String) -> some View {
        TableScreen(error: message) {
            ScreenTitle("Which of these is you?")
            ErrorNote(message)
            PrimaryButton("Try again", action: load)
            TextLink("I'm not on the list") {
                model.notOnList()
            }
        }
        .tableScene(.signIn)
    }

    private var onTheCloth: some View {
        GeometryReader { space in
            let isCard = TableLayout.isCard(width: space.size.width)
            // Two places of the usual size and the room round them need 372.
            let twoAcross: PlaceSetting.Size = isCard ? .card : space.size.width < 372 ? .narrow : .phone
            // One column at accessibility sizes, and for everyone where any name has a word that
            // would not fit its place. Names are never made smaller.
            let isColumn = typeSize.isAccessibilitySize || widestWord > twoAcross.width
            let size: PlaceSetting.Size = isColumn && !isCard ? .phone : twoAcross
            // On a phone the title starts 92 points down the screen. In one column the room is
            // wanted, so it starts just under the safe area.
            let top = isCard ? Space.xl
                : isColumn ? Space.m
                : max(92 - space.safeAreaInsets.top, Space.l)
            ScrollView {
                words(size: size, isColumn: isColumn)
                    // Round the words at their own width: any wider and dishes beside them would go.
                    .wordsOnCloth()
                    .padding(.horizontal, size == .narrow ? Space.l : 20)
                    .padding(.top, top)
                    .padding(.bottom, Space.xl)
                    .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: isCard ? .center : .top)
            }
            // A screen that fits does not move, so no dish comes and goes. There is no keyboard.
            .scrollBounceBehavior(.basedOnSize)
            .tableScrolling(to: model.error)
            .background {
                PlaceSetting.WidestWord(names: names, size: twoAcross)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widestWord = $0 }
            }
        }
        .tableScene(.who)
    }

    private var names: [String] {
        if case .loaded(let adults) = model.list { adults.map(\.name) } else { [] }
    }

    @ViewBuilder
    private func words(size: PlaceSetting.Size, isColumn: Bool) -> some View {
        let isCard = size == .card
        let stack = VStack(alignment: isColumn ? .leading : .center, spacing: 0) {
            ScreenTitle("Which of these is you?", isLarge: isCard)
                .multilineTextAlignment(isColumn ? .leading : .center)

            Group {
                if case .loaded(let adults) = model.list {
                    AdultPlaces(adults: adults, model: model, size: size, isColumn: isColumn)
                } else {
                    spinner(size: size)
                }
            }
            // 44 above the coloured circles, whose ring takes 7 of it.
            .padding(.top, 37)

            if let error = model.error {
                // On its own panel: red on cloth is not a checked pair.
                ErrorNote(error)
                    .padding(Space.l)
                    .background(Palette.background, in: .rect(cornerRadius: Radius.card))
                    .frame(maxWidth: 375)
                    .padding(.top, Space.xl)
            }

            notOnListPill(isColumn: isColumn)
                .padding(.top, model.error == nil ? 38 : Space.l)
        }
        if isColumn {
            stack.frame(maxWidth: isCard ? 460 : 375, alignment: .leading)
        } else {
            stack
        }
    }

    /// As tall as a row of places, so that the pill does not jump when two adults arrive.
    private func spinner(size: PlaceSetting.Size) -> some View {
        PlaceSetting(name: " ", index: 0, isBusy: false, size: size)
            .hidden()
            .overlay {
                ProgressView()
                    .tint(Palette.ink)
                    .accessibilityLabel("Loading")
            }
    }

    private func notOnListPill(isColumn: Bool) -> some View {
        let isEnabled = model.pickingID == nil
        return Button {
            model.notOnList()
        } label: {
            Text("I'm not on the list")
                .font(.bodyText.weight(.semibold))
                .multilineTextAlignment(isColumn ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.xl)
                .padding(.vertical, Space.m)
                .frame(maxWidth: isColumn ? .infinity : nil, minHeight: 48, alignment: .leading)
                .foregroundStyle(isEnabled ? Palette.brand : Palette.mute)
                // A pill on one line, a rounded panel on two.
                .background(Palette.background, in: .rect(cornerRadius: Radius.hero))
                .contentShape(.rect(cornerRadius: Radius.hero))
        }
        .buttonStyle(PressStyle())
        .disabled(!isEnabled)
    }

    private func load() {
        Task {
            await model.load()
            announceFailure()
        }
    }

    private func announceFailure() {
        if case .failed(let message) = model.list { announce(message) }
    }
}

/// The adults to choose from, two across with an odd one centred, or in one column.
struct AdultPlaces: View {
    let adults: [MemberSummary]
    let model: WhichIsYouModel
    let size: PlaceSetting.Size
    let isColumn: Bool

    var body: some View {
        let across = isColumn ? 1 : 2
        let rows = stride(from: 0, to: adults.count, by: across).map {
            Array(adults[$0..<min($0 + across, adults.count)])
        }
        VStack(spacing: isColumn ? 20 : Space.xxl) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(alignment: .top, spacing: 20) {
                    ForEach(row, content: place)
                }
            }
        }
    }

    private func place(_ member: MemberSummary) -> some View {
        Button {
            Task {
                await model.pick(member)
                announce(model.error)
            }
        } label: {
            PlaceSetting(
                name: member.name,
                index: member.position,
                isBusy: model.pickingID == member.id,
                size: size,
                isBeside: isColumn
            )
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(model.pickingID != nil)
        // The name once, not the initial's and then the text's.
        .accessibilityLabel(model.label(for: member))
    }
}
