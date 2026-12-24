import SwiftUI
import Testing
@testable import MealPlanner

/// Family setup in a window, with someone's details open.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class SetupFlowViewTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "SetupFlowViewTests-\(UUID())"
    private let defaults: UserDefaults
    private let app: AppModel

    init() {
        defaults = UserDefaults(suiteName: suite)!
        app = AppModel(auth: auth, households: households, defaults: defaults)
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// An iPad turned or resized while someone types. The sheet becomes a card beside the table, then
    /// under it, and a sheet again.
    @Test func aNameBeingTypedSurvivesTheWindowChangingShape() async throws {
        let model = try await model(for: nil)
        let me = try #require(model.openPersonID)
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)

        let field = try #require(window.first(UITextField.self))
        #expect(field.becomeFirstResponder())
        field.insertText("Sam")
        try await layOut(window)

        for size in [CGSize(width: 800, height: 700), CGSize(width: 700, height: 900), CGSize(width: 400, height: 800)] {
            window.frame.size = size
            try await layOut(window)
            // The very same field, so its cursor and keyboard stay too.
            #expect(window.first(UITextField.self) === field, "At \(size)")
            #expect(field.isFirstResponder, "At \(size)")
            #expect(field.text == "Sam", "At \(size)")
            #expect(model.openPersonID == me, "At \(size)")
            #expect(SetupDraft.load(from: defaults)?.people.map(\.name) == ["Sam"], "At \(size)")
        }
    }

    /// Whether everyone has a place or is in a list does not change under someone who is typing.
    @Test func typingANameTooLongForAPlaceKeepsThePlacesUntilDone() async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam"), DraftPerson(name: "Alex")]))
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 700, height: 1000))
        defer { window.isHidden = true }
        try await layOut(window)
        #expect(hasPlates(window))

        model.openPerson(model.draft.people[0].id)
        try await layOut(window)
        #expect(hasPlates(window))
        model.draft.people[0].name = "Bartholomewandchristopher"
        try await layOut(window)
        #expect(hasPlates(window), "It became a list while a name was typed")

        model.closePerson()
        try await layOut(window)
        #expect(!hasPlates(window), "A name too long for a place did not make a list")
    }

    /// Nor does anyone's plate move, as the name grows too long for its line.
    @Test func typingANameMovesNobodysPlate() async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam"), DraftPerson(name: "Alex")]))
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 700, height: 1000))
        defer { window.isHidden = true }
        model.openPerson(model.draft.people[0].id)
        try await layOut(window)
        let before = try #require(plateStart(window))

        model.draft.people[0].name = "Christopherson"
        try await layOut(window)
        #expect(plateStart(window) == before, "Alex's plate moved while Sam's name was typed")

        model.closePerson()
        try await layOut(window)
        #expect(hasPlates(window))
        #expect(plateStart(window) != before, "The name has a line to itself without the plates moving")
    }

    /// Nothing of one person's details is kept for the next.
    @Test func anotherPersonsDetailsStartAfresh() async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam"), DraftPerson(name: "Alex")]))
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        model.openPerson(model.draft.people[0].id)
        try await layOut(window)
        let field = try #require(window.first(UITextField.self))
        #expect(field.becomeFirstResponder())

        model.openPerson(model.draft.people[1].id)
        try await layOut(window)
        let other = try #require(window.first(UITextField.self))
        #expect(other !== field)
        #expect(other.text == "Alex")
        #expect(!other.isFirstResponder)
    }

    /// The words that everyone had before the details were opened are a new width in a new text size.
    @Test func aNewTextSizeIsMeasuredAgainWhileDetailsAreOpen() async throws {
        let model = try await model(for: SetupDraft(people: [
            DraftPerson(name: "Christopherson"), DraftPerson(name: "Alex"),
        ]))
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 684, height: 1000))
        defer { window.isHidden = true }
        window.traitOverrides.preferredContentSizeCategory = .large
        model.openPerson(model.draft.people[1].id)
        try await layOut(window)
        #expect(hasPlates(window))
        let field = try #require(window.first(UITextField.self))
        #expect(field.becomeFirstResponder())
        field.insertText("a")

        window.traitOverrides.preferredContentSizeCategory = .extraExtraExtraLarge
        try await layOut(window)
        #expect(!hasPlates(window), "Still going by the width in the old text size")
        #expect(window.first(UITextField.self) === field)
        #expect(field.isFirstResponder, "The keyboard went away")

        window.traitOverrides.preferredContentSizeCategory = .large
        try await layOut(window)
        #expect(hasPlates(window))
    }

    /// Beside a card a small iPad window leaves the meals too little room to be on the table.
    @Test(arguments: [UIContentSizeCategory.large, .extraExtraExtraLarge])
    func mealsWithNoRoomOnTheTableAreChips(typeSize: UIContentSizeCategory) async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam")]))
        model.next()
        try #require(model.step == .together && model.draft.together.dinner)
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 1194, height: 834))
        defer { window.isHidden = true }
        window.traitOverrides.preferredContentSizeCategory = typeSize

        for (size, isList) in [
            (CGSize(width: 1194, height: 834), false), (CGSize(width: 819, height: 650), false),
            (CGSize(width: 818, height: 650), true), (CGSize(width: 700, height: 650), true),
            (CGSize(width: 819, height: 650), false),
        ] {
            window.frame.size = size
            try await layOut(window)
            #expect(hasChosenChip(window) == isList, "At \(size)")
        }
    }

    /// Nor is there room in a narrow window that is short, which only an iPad has.
    @Test(arguments: [
        (UIContentSizeCategory.large, 450.0, true), (.large, 550, false),
        (.extraExtraExtraLarge, 550, true), (.extraExtraExtraLarge, 650, false),
    ])
    func mealsAreChipsInAShortWindow(typeSize: UIContentSizeCategory, height: Double, isList: Bool) async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam")]))
        model.next()
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 500, height: height))
        defer { window.isHidden = true }
        window.traitOverrides.preferredContentSizeCategory = typeSize
        try await layOut(window)
        #expect(hasChosenChip(window) == isList)
    }

    // MARK: Double taps

    /// The second touch of a double tap is lost, whatever the first one changed, and the next is not.
    @Test func touchesAreIgnoredForAMomentAfterEveryChange() async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam"), DraftPerson(name: "Leo")]))
        let window = try host(SetupFlowView(model: model), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        #expect(takesTouches(window))
        let leo = model.draft.people[1].id
        let changes: [(String, () -> Void)] = [
            ("opening someone", { model.openPerson(leo) }), ("Done", { model.closePerson() }),
            ("going on", { model.next() }), ("going back", { model.back() }),
        ]
        for (change, make) in changes {
            make()
            #expect(try await touches(window, are: false), "Not ignored after \(change)")
            #expect(try await touches(window, are: true), "Ignored for ever after \(change)")
        }
    }

    /// A second change starts the wait again, and a screen that goes and comes back does not stay without
    /// touches.
    @Test func theWaitStartsAgainAndAlwaysEnds() async throws {
        let place = Place()
        let window = try host(Guarded(place: place), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        #expect(takesTouches(window))
        place.number = 1
        try await Task.sleep(for: .seconds(2))
        #expect(!takesTouches(window))
        place.number = 2
        try await Task.sleep(for: .seconds(2))
        #expect(!takesTouches(window), "The wait after the first change ended the second's")

        let screen = window.rootViewController
        window.rootViewController = UIViewController()
        try await Task.sleep(for: .milliseconds(300))
        window.rootViewController = screen
        window.layoutIfNeeded()
        try await Task.sleep(for: .seconds(4))
        #expect(takesTouches(window), "It never takes touches again")
    }

    @Observable
    final class Place { var number = 0 }

    private struct Guarded: View {
        let place: Place

        var body: some View {
            ScrollView { Color.red.frame(height: 2000) }
                .modifier(DoubleTapGuard(place: [place.number], pause: .seconds(3)))
        }
    }

    /// Waits for touches to be taken, or not to be.
    private func touches(_ window: UIWindow, are wanted: Bool) async throws -> Bool {
        for _ in 0..<200 where takesTouches(window) != wanted { try await Task.sleep(for: .milliseconds(10)) }
        return takesTouches(window) == wanted
    }

    /// Whether a touch in the middle of the window gets as far as what scrolls there.
    private func takesTouches(_ window: UIWindow) -> Bool {
        window.layoutIfNeeded()
        var view = window.hitTest(CGPoint(x: window.bounds.midX, y: window.bounds.midY), with: nil)
        while let now = view, !(now is UIScrollView) { view = now.superview }
        return view != nil
    }

    /// Setup for a signed-in adult whose household has nobody in it yet, with these answers left over.
    private func model(for draft: SetupDraft?) async throws -> SetupModel {
        draft?.save(to: defaults)
        await households.set(household: summary(memberCount: 0))
        let app = app
        Task { await app.start() }
        auth.send(true)
        for _ in 0..<500 where app.phase != .setup { try await Task.sleep(for: .milliseconds(10)) }
        try #require(app.phase == .setup)
        return SetupModel(app: app)
    }

    private func layOut(_ window: UIWindow) async throws {
        window.layoutIfNeeded()
        // SwiftUI catches up on a later turn of the run loop, and then things slide.
        try await Task.sleep(for: .milliseconds(900))
    }

    /// Whether Alex has a plate on the table: there is more of its colour than a list or a dish has.
    private func hasPlates(_ window: UIWindow) -> Bool {
        platePixels(window).reduce(0, +) > 4000
    }

    /// How far from the left Alex's plate starts.
    private func plateStart(_ window: UIWindow) -> Int? {
        platePixels(window).firstIndex { $0 > 30 }
    }

    /// Whether there is a chosen chip on the card beside the table. It and "Next" are the only things
    /// there with as much of `Palette.brand` on a line, one above the other.
    private func hasChosenChip(_ window: UIWindow) -> Bool {
        let card = Int(window.bounds.width - SetupLayout.besideWidth)
        let lines = pixels(of: [0x1E, 0x3F, 0x2E], in: window).map { $0[card...].count { $0 } > 60 }
        return zip([false] + lines, lines).count { !$0 && $1 } > 1
    }

    /// How much of the colour of Alex's plate there is in each column.
    private func platePixels(_ window: UIWindow) -> [Int] {
        // `Palette.person2`.
        let rows = pixels(of: [0xDC, 0x6E, 0x33], in: window)
        return (0..<Int(window.bounds.width)).map { column in rows.count { $0[column] } }
    }

    /// Where a colour of the light appearance is, row by row.
    private func pixels(of colour: [Int], in window: UIWindow) -> [[Bool]] {
        window.overrideUserInterfaceStyle = .light
        let size = window.bounds.size
        let (width, height) = (Int(size.width), Int(size.height))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            UIGraphicsPushContext(context)
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            UIGraphicsPopContext()
        }
        return (0..<height).map { row in
            (0..<width).map { column in
                let start = (row * width + column) * 4
                return (0..<3).allSatisfy { abs(Int(pixels[start + $0]) - colour[$0]) <= 3 }
            }
        }
    }
}
