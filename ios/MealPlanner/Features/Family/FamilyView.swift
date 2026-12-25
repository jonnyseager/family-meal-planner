import SwiftUI

/// The Family tab: everyone round their table, as in setup, with all their allergies.
struct FamilyView: View {
    private enum Sheet: Identifiable {
        case invite, whichIsYou
        var id: Self { self }
    }

    private let app: AppModel
    private let leaving: LeavingModel
    @State private var model: FamilyModel
    /// Here and not on its sheet, which can be closed while a code is being made.
    @State private var inviting: InviteModel
    @State private var sheet: Sheet?
    /// How wide the widest word is that anyone's place has to hold, in each lettering.
    @State private var widestWords: [SetupPlace.Lettering: CGFloat] = [:]
    /// Never asked for a scene, so it is bare cloth.
    @State private var table = Table()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppModel, leaving: LeavingModel) {
        self.app = app
        self.leaving = leaving
        _model = State(initialValue: FamilyModel(app: app))
        _inviting = State(initialValue: InviteModel(app: app))
    }

    var body: some View {
        GeometryReader { space in
            let room = SetupRoom(space, isFamilyTab: true)
            let size = placeSize(in: room)
            ScrollView {
                switch model.state {
                case .loading:
                    loading(in: room)
                case .failed(let why):
                    failure(why, in: room)
                case .loaded(let people):
                    family(people, size: size, in: room)
                }
            }
            .refreshable { await readAgain() }
            // Above a list the dishes go on up behind the clock.
            .tableScrolling(to: nil, startsUnderClock: isLoaded && size == nil)
        }
        .background { TableBackdrop(table: table) }
        // Each time the page comes up, and when the app comes back to the front.
        .task(id: scenePhase) {
            if scenePhase == .active { await model.load() }
        }
        // They are in another household. What is up, and any code, is about the one before.
        .onChange(of: model.householdID) {
            sheet = nil
            inviting = InviteModel(app: app)
            // Nobody to read when they are out of it, and this page is going.
            if $1 != nil { Task { await model.load() } }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .invite: InviteSheet(model: inviting)
            case .whichIsYou: ChooseMeSheet(app: app)
            }
        }
    }

    /// Because they asked, so VoiceOver is told if it came to nothing.
    private func readAgain() async {
        await model.load()
        switch (model.state, model.note) {
        case (.failed(let why), _): announce(why)
        case (_, let note?) where note != .whichIsYou: announce(note.text)
        default: break
        }
    }

    // MARK: Before there is anyone to show

    private func loading(in room: SetupRoom) -> some View {
        VStack(spacing: 0) {
            title(in: room)
            ProgressView()
                .tint(Palette.ink)
                .accessibilityLabel("Loading")
                .frame(maxHeight: .infinity)
        }
        .frame(minHeight: room.inside.height)
    }

    private func failure(_ why: String, in room: SetupRoom) -> some View {
        SetupLayout(room: room, drawn: Self.sheetTop(in: room, isList: false)) {
            title(in: room)
                .frame(maxHeight: .infinity, alignment: .top)
            sheet(isCard: room.isCard) {
                ScreenTitle("We couldn't read your family", font: .questionRubik)
                ErrorNote(why)
                    .padding(.top, Space.s)
                PrimaryButton(
                    "Try again", isEnabled: !model.isReading, progressLabel: model.isReading ? "Loading" : nil
                ) {
                    Task { await readAgain() }
                }
                .padding(.top, Space.xl)
            }
        }
    }

    // MARK: The family

    private var isLoaded: Bool {
        if case .loaded = model.state { true } else { false }
    }

    /// Nil when they are in a list: the text is very large, or a word is too wide for a place.
    private func placeSize(in room: SetupRoom) -> SetupPlace.Size? {
        guard case .loaded(let people) = model.state, !typeSize.isAccessibilitySize else { return nil }
        return room.placeSize(for: people.count, on: .family, widestWords: widestWords)
    }

    private func family(_ people: [MemberSummary], size: SetupPlace.Size?, in room: SetupRoom) -> some View {
        SetupLayout(room: room, drawn: Self.sheetTop(in: room, isList: size == nil)) {
            if let size {
                places(for: people, size: size, in: room)
            } else {
                strip(in: room)
            }
            sheet(isCard: room.isCard) {
                if size == nil {
                    list(of: people, isCard: room.isCard)
                } else {
                    invite
                    later
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, room.isCard ? 0 : Space.xxl)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Space.m)
                }
            }
        }
        .background { measure(people) }
    }

    /// Where the sheet's top is drawn, on an iPhone 852 tall.
    private static func sheetTop(in room: SetupRoom, isList: Bool) -> CGFloat {
        room.height(drawnAt: isList ? 196 : 578)
    }

    /// How wide their widest word is in each lettering, now and whenever it changes.
    private func measure(_ people: [MemberSummary]) -> some View {
        ForEach(SetupPlace.Lettering.allCases, id: \.self) { lettering in
            FamilyPlace.WidestWord(people: people, myMemberID: model.myMemberID, lettering: lettering)
                .hidden()
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { widestWords[lettering] = $0 }
        }
    }

    /// Everyone in the seat they had in setup.
    private func places(for people: [MemberSummary], size: SetupPlace.Size, in room: SetupRoom) -> some View {
        VStack(spacing: 0) {
            title(in: room)
            note
                .padding(.horizontal, 20)
                .padding(.top, Space.s)
            FamilyTable(
                count: people.count, size: size, widestWord: widestWords[size.lettering] ?? 0,
                spread: room.spread(for: people.count, on: .family), top: Space.l
            ) {
                DishPicture(dish: .bolognese, diameter: size.dish)
                    .onTable(.middle, circle: size.dish)
                ForEach(seated(people), id: \.member.id) { place in
                    FamilyPlace(member: place.member, index: place.index, isMe: model.isMe(place.member), size: size)
                        .onTable(.seat(place.seat), circle: size.rim)
                }
            }
            // Out of the sheet's shadow, which would grey the lowest labels.
            .padding(.bottom, Space.m)
        }
    }

    private func seated(_ people: [MemberSummary]) -> [(member: MemberSummary, index: Int, seat: Seat)] {
        zip(people, Seating.seats(for: people.count)).enumerated().map { ($1.0, $0, $1.1) }
    }

    /// Dishes only, above a list.
    private func strip(in room: SetupRoom) -> some View {
        ZStack(alignment: .top) {
            ForEach(room.dishesAboveFamilyList, id: \.dish) { laid in
                DishPicture(dish: laid.dish, diameter: laid.diameter)
                    .position(x: room.tableWidth / 2 + laid.centre.x, y: laid.centre.y)
            }
            TabTitle(nil, isLarge: room.isCard) { FamilyMenu(leaving: leaving) }
        }
        .frame(height: room.isCard ? 300 : Self.sheetTop(in: room, isList: true))
    }

    @ViewBuilder
    private func list(of people: [MemberSummary], isCard: Bool) -> some View {
        ScreenTitle("Family", isLarge: isCard)
            .accessibilitySortPriority(ReadingOrder.title)
        note
            .padding(.top, Space.m)
        FamilyRows(rows: people.enumerated().map { FamilyRow(member: $1, index: $0, isMe: model.isMe($1)) })
            .padding(.top, Space.m)
        later
            .padding(.top, Space.m)
        invite
            .padding(.top, Space.l)
    }

    // MARK: What is on both

    private func title(in room: SetupRoom) -> some View {
        TabTitle("Family", isLarge: room.isCard, windowButtons: room.windowButtons) { FamilyMenu(leaving: leaving) }
    }

    @ViewBuilder
    private var note: some View {
        if let note = model.note {
            FamilyNote(note: note, isReading: model.isReading) {
                switch note {
                case .allergiesNotRead, .notChecked: Task { await readAgain() }
                case .whichIsYou: sheet = .whichIsYou
                }
            }
        }
    }

    private var invite: some View {
        PrimaryButton("Invite another adult", systemImage: "person.badge.plus", isOutlined: true) {
            sheet = .invite
        }
    }

    private var later: some View {
        Text("You'll be able to change your family's details in a later version.")
            .font(.noteText)
            .foregroundStyle(Palette.mute)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// At the bottom, going on behind the tab bar, or a card under the table.
    private func sheet(isCard: Bool, @ViewBuilder words: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0, content: words)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, isCard ? Space.xxl : 20)
            .padding(.top, isCard ? 30 : Space.xl)
            .padding(.bottom, isCard ? Space.xxl : Space.l)
            .tableSheet(isCard: isCard)
    }
}

private extension SetupRoom {
    /// The strip of dishes above the list, clear of the menu.
    var dishesAboveFamilyList: [(dish: Dish, diameter: CGFloat, centre: CGPoint)] {
        guard !isCard else { return Self.dishesAboveCard }
        return [
            (.bolognese, 150 * scale, point(70, 126)),
            (.porridge, 107 * scale, point(214, 101)),
            (.sandwich, 130 * scale, point(349, 174)),
        ]
    }
}

#if DEBUG
#Preview {
    if let app = offlineModel(arguments: ["-signedIn", "familyme"]) {
        FamilyView(app: app, leaving: LeavingModel(app: app))
    }
}
#endif
