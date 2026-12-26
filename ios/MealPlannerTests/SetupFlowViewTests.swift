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

    private func screen(for model: SetupModel) -> SetupFlowView {
        SetupFlowView(model: model, leaving: LeavingModel(app: app))
    }

    /// An iPad turned or resized while someone types. The sheet becomes a card beside the table, then
    /// under it, and a sheet again.
    @Test func aNameBeingTypedSurvivesTheWindowChangingShape() async throws {
        let model = try await model(for: nil)
        let me = try #require(model.openPersonID)
        let window = try host(screen(for: model), size: CGSize(width: 400, height: 800))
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
        let window = try host(screen(for: model), size: CGSize(width: 700, height: 1000))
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
        let window = try host(screen(for: model), size: CGSize(width: 700, height: 1000))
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
        let window = try host(screen(for: model), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        model.openPerson(model.draft.people[0].id)
        try await layOut(window)
        let field = try #require(window.first(UITextField.self))
        #expect(field.becomeFirstResponder())

        model.openPerson(model.draft.people[1].id)
        // Until then it is still the field of the last one.
        try await eventually { window.first(UITextField.self).map { $0 !== field } == true }
        try await layOut(window)
        let other = try #require(window.first(UITextField.self))
        #expect(other !== field)
        #expect(other.text == "Alex")
        #expect(!other.isFirstResponder)
    }

    /// They turn out to be in another household that is still to be set up, and never leave setup. What they
    /// answer now is saved for that one. What had been kept is on its table.
    @Test func setupStartsAgainInAnotherHousehold() async throws {
        _ = try await model(for: nil)
        let window = try host(RootView(app: app), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        #expect(window.first(UITextField.self) != nil)

        try await goToAnotherHousehold(window)
        let field = try #require(window.first(UITextField.self))
        #expect(field.becomeFirstResponder())
        field.insertText("Alex")
        try await layOut(window)
        #expect(SetupDraft.load(from: defaults)?.people.map(\.name) == ["Alex"], "It is not saved for this one")

        try await goToAnotherHousehold(window)
        #expect(window.first(UITextField.self) == nil, "They are still on the screen for the last one")
        #expect(SetupDraft.load(from: defaults)?.people.map(\.name) == ["Alex"])
    }

    /// The one they were in went by itself, so nothing they have answered is cleared.
    private func goToAnotherHousehold(_ window: UIWindow) async throws {
        let before = app.householdID
        await households.set(household: summary(memberCount: 0))
        await app.refresh()
        #expect(app.phase == .setup)
        #expect(app.householdID != before)
        try await layOut(window)
    }

    /// "Remove", chosen in the moment after they are closed and before their details have gone.
    @Test func removeDoesNothingOnceTheyAreClosed() async throws {
        let wasOn = try setAccessibility(on: true)
        defer { _ = try? setAccessibility(on: wasOn) }
        let model = try await model(for: SetupDraft(people: [
            DraftPerson(name: "Sam"), DraftPerson(), DraftPerson(name: "Alex"),
        ]))
        let ids = model.draft.people.map(\.id)

        // With nothing to lose they would go at once.
        model.openPerson(ids[1])
        var window = try host(PersonDetails(model: model, id: ids[1]))
        try await layOut(window)
        let remove = try #require(window.element(labelled: "Remove this person"))
        model.openPerson(ids[2])
        remove.accessibilityActivate()
        #expect(model.draft.people.map(\.id) == ids)
        window.isHidden = true

        // Or it would ask.
        window = try host(PersonDetails(model: model, id: ids[2]))
        defer { window.isHidden = true }
        try await layOut(window)
        let removeAlex = try #require(window.element(labelled: "Remove Alex"))
        model.closePerson()
        removeAlex.accessibilityActivate()
        // Nothing happens, so there is nothing to wait for but time.
        try await Task.sleep(for: .seconds(1))
        #expect(window.rootViewController?.presentedViewController == nil, "It asked")

        // Or it has asked already.
        model.openPerson(ids[2])
        try await layOut(window)
        try #require(window.element(labelled: "Remove Alex")).accessibilityActivate()
        func alert() -> UIAlertController? { window.rootViewController?.presentedViewController as? UIAlertController }
        try await eventually { alert().map { !$0.isBeingPresented } == true }
        let question = try #require(alert())
        #expect(question.title == "Remove Alex?")
        model.closePerson()
        try #require(question.view.element(labelled: "Remove")).accessibilityActivate()
        // What the button does is done as the alert goes.
        try await eventually { alert() == nil }
        #expect(model.draft.people.map(\.id) == ids)
    }

    /// The words that everyone had before the details were opened are a new width in a new text size.
    @Test func aNewTextSizeIsMeasuredAgainWhileDetailsAreOpen() async throws {
        let model = try await model(for: SetupDraft(people: [
            DraftPerson(name: "Christopherson"), DraftPerson(name: "Alex"),
        ]))
        let window = try host(screen(for: model), size: CGSize(width: 684, height: 1000))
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
        let window = try host(screen(for: model), size: CGSize(width: 1194, height: 834))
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
        let window = try host(screen(for: model), size: CGSize(width: 500, height: height))
        defer { window.isHidden = true }
        window.traitOverrides.preferredContentSizeCategory = typeSize
        try await layOut(window)
        #expect(hasChosenChip(window) == isList)
    }

    // MARK: Double taps

    /// A finger that came down before what is there was shown, or too soon after, was meant for something else.
    @Test func whatMattersIsWhenTheFingerCameDown() {
        let shown: TimeInterval = 1000
        let settled = shown + DoubleTapGuard.pause
        for tooSoon in [0, shown - 0.2, shown, shown + 0.2, settled.nextDown, settled] {
            #expect(!DoubleTapGuard.counts(fingerDown: tooSoon, shown: shown), "At \(tooSoon)")
        }
        for later in [settled.nextUp, settled + 0.2, settled + 1000] {
            #expect(DoubleTapGuard.counts(fingerDown: later, shown: shown), "At \(later)")
        }
    }

    @Test func noTouchCountsUntilTheNewScreenIsShown() {
        for time in [0, 1000, .greatestFiniteMagnitude] as [TimeInterval] {
            #expect(!DoubleTapGuard.counts(fingerDown: time, shown: nil), "At \(time)")
        }
    }

    @Test func whatIsThereFromTheStartCanBeTouchedAtOnce() {
        #expect(DoubleTapGuard.counts(fingerDown: 0, shown: -.infinity))
    }

    /// The second touch of a double tap is lost, whatever the first one changed, and the next is not.
    @Test func touchesAreIgnoredForAMomentAfterEveryChange() async throws {
        let model = try await model(for: SetupDraft(people: [DraftPerson(name: "Sam"), DraftPerson(name: "Leo")]))
        let window = try host(screen(for: model), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        #expect(takesTouches(window))
        let leo = model.draft.people[1].id
        let changes: [(String, () -> Void)] = [
            ("opening someone", { model.openPerson(leo) }), ("Done", { model.closePerson() }),
            ("going on", { model.next() }), ("going back", { model.back() }),
        ]
        for (change, make) in changes {
            let before = now
            make()
            #expect(!takesTouches(window), "Not ignored after \(change)")
            #expect(try await takesTouchesInTheEnd(window), "Ignored for ever after \(change)")
            #expect(now > before + DoubleTapGuard.pause, "Not ignored for long enough after \(change)")
            #expect(!takesTouches(window, fingerDown: before), "A late touch gets through after \(change)")
            #expect(!takesTouches(window, fingerDown: before + 0.2), "A late touch gets through after \(change)")
        }
    }

    /// Both touches can be waiting, and then the second is handled before the view knows of a change.
    @Test func noTouchCountsOnceSomethingElseIsOnItsWay() {
        let shield = TouchShield(place: [0])
        shield.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        #expect(shield.hitTest(CGPoint(x: 200, y: 400), with: Touch(at: now)) == nil)
        shield.latest = { [1] }
        #expect(shield.hitTest(CGPoint(x: 200, y: 400), with: Touch(at: now)) === shield)
    }

    /// A pointer moving over the screen and a trackpad's scroll choose nothing, and may not say when they
    /// were made.
    @Test(arguments: [UIEvent.EventType.hover, .scroll])
    func whatChoosesNothingIsNeverIgnored(kind: UIEvent.EventType) async throws {
        let place = Place()
        let window = try host(Guarded(place: place), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        place.number = 1
        #expect(!takesTouches(window))
        #expect(scrolls(window.hitTest(CGPoint(x: 200, y: 400), with: Touch(at: 0, kind: kind))))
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
        #expect(try await takesTouchesInTheEnd(window))
        let afterTheFirst = now
        #expect(takesTouches(window, fingerDown: afterTheFirst))
        place.number = 2
        #expect(try await takesTouchesInTheEnd(window))
        #expect(!takesTouches(window, fingerDown: afterTheFirst), "Only the first change was waited for")

        place.number = 3
        let screen = try #require(window.rootViewController)
        window.rootViewController = UIViewController()
        try await eventually { !place.isShown }
        #expect(screen.view.window == nil, "It has not gone")
        window.rootViewController = screen
        try await eventually { place.isShown }
        #expect(screen.view.window === window, "It has not come back")
        #expect(try await takesTouchesInTheEnd(window), "It never takes touches again")
    }

    /// Going on and straight back, say. The second screen is waited for in full, from when it was shown.
    @Test func aChangeDuringTheWaitStartsItAgain() async throws {
        let place = Place()
        let window = try host(Guarded(place: place), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        place.number = 1
        // Shown, as a finger that came down much later would count, but not for long enough yet. A new
        // time at each go: SwiftUI has the same answer again for the same one.
        for _ in 0..<200 where !takesTouches(window, fingerDown: now + 1000) {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(takesTouches(window, fingerDown: now + 1000))
        #expect(!takesTouches(window))

        let second = now
        place.number = 2
        #expect(!takesTouches(window, fingerDown: now + 1000), "The second screen has not been shown yet")
        #expect(try await takesTouchesInTheEnd(window))
        #expect(!takesTouches(window, fingerDown: second + DoubleTapGuard.pause), "Only the first was waited for")
    }

    /// To ask what is where is not a touch, so there is nothing to wait for.
    @Test func whatIsThereCanBeFoundAtOnce() async throws {
        let place = Place()
        let window = try host(Guarded(place: place), size: CGSize(width: 400, height: 800))
        defer { window.isHidden = true }
        try await layOut(window)
        place.number = 1
        #expect(!takesTouches(window))
        #expect(scrolls(window.hitTest(CGPoint(x: 200, y: 400), with: nil)))
    }

    @Observable
    final class Place {
        var number = 0
        /// Whether SwiftUI has the screen up.
        @ObservationIgnored var isShown = false
    }

    private struct Guarded: View {
        let place: Place

        var body: some View {
            ScrollView { Color.red.frame(height: 2000) }
                .modifier(DoubleTapGuard { [place] in [place.number] })
                .onAppear { place.isShown = true }
                .onDisappear { place.isShown = false }
        }
    }

    /// A finger that came down when it says, or something else that a pointer does.
    private final class Touch: UIEvent {
        private let time: TimeInterval
        private let kind: UIEvent.EventType
        init(at time: TimeInterval, kind: UIEvent.EventType = .touches) {
            self.time = time
            self.kind = kind
        }
        override var type: UIEvent.EventType { kind }
        override var timestamp: TimeInterval { time }
    }

    /// In seconds since the device started, as touches are.
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Waits for a finger that comes down now to be felt.
    private func takesTouchesInTheEnd(_ window: UIWindow) async throws -> Bool {
        for _ in 0..<200 where !takesTouches(window) { try await Task.sleep(for: .milliseconds(10)) }
        return takesTouches(window)
    }

    /// Whether a touch in the middle of the window gets as far as what scrolls there. The finger came down
    /// now, unless it says.
    private func takesTouches(_ window: UIWindow, fingerDown: TimeInterval? = nil) -> Bool {
        window.layoutIfNeeded()
        let middle = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        return scrolls(window.hitTest(middle, with: Touch(at: fingerDown ?? now)))
    }

    private func scrolls(_ found: UIView?) -> Bool {
        var view = found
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

    /// Waits for what the screen does in its own time. Bounded, so one that never does it fails the test.
    private func eventually(_ condition: () -> Bool) async throws {
        for _ in 0..<1000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out")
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
