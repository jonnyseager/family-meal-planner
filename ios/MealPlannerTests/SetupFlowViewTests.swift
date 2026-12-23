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

    /// How much of the colour of Alex's plate there is in each column.
    private func platePixels(_ window: UIWindow) -> [Int] {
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
        // `Palette.person2` in the light appearance.
        let colour = [0xDC, 0x6E, 0x33]
        return (0..<width).map { column in
            (0..<height).count { row in
                let start = (row * width + column) * 4
                return (0..<3).allSatisfy { abs(Int(pixels[start + $0]) - colour[$0]) <= 3 }
            }
        }
    }
}
