import XCTest

/// The six code boxes, on the gallery's empty invite field. `typeText` goes at full speed, so a
/// dropped, doubled or reordered character shows up here.
final class CodeFieldTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTypingAndDelete() {
        let (app, field) = openGallery()
        field.tap()
        field.typeText("k7m2")
        assertValue(of: field, is: "K7M2")
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        assertValue(of: field, is: "K7M")
        add(screenshot(named: "typing"))
        XCTAssertTrue(app.keyboards.firstMatch.exists)
    }

    @MainActor
    func testOneCharacterTooMany() {
        let (_, field) = openGallery()
        field.tap()
        field.typeText("K7M2PQR")
        assertValue(of: field, is: "K7M2PQ")
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        assertValue(of: field, is: "K7M2P")
    }

    @MainActor
    func testSpaceThenDelete() {
        let (_, field) = openGallery()
        field.tap()
        field.typeText("K7 ")
        assertValue(of: field, is: "K7")
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        assertValue(of: field, is: "K")
    }

    @MainActor
    func testTapOnTheFirstBoxTypesAtTheEnd() {
        let (_, field) = openGallery()
        // The real field covers the boxes, top to bottom.
        XCTAssertGreaterThanOrEqual(field.frame.height, 58)
        field.tap()
        field.typeText("K7M")
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        field.typeText("2")
        assertValue(of: field, is: "K7M2")
    }

    @MainActor
    func testPastingALink() {
        UIPasteboard.general.string = "mealplanner://join/K7M2PQ"
        let (app, field) = openGallery()
        // The first touch of an unfocused field only focuses it, as anywhere on iOS.
        field.tap()
        paste(into: field, in: app)
        assertValue(of: field, is: "K7M2PQ")
    }

    @MainActor
    func testPastingOverAFullRow() {
        UIPasteboard.general.string = "ABCDEF"
        let (app, field) = openGallery()
        field.tap()
        field.typeText("K7M2PQ")
        assertValue(of: field, is: "K7M2PQ")
        paste(into: field, in: app)
        assertValue(of: field, is: "ABCDEF")
    }

    /// A link is rewritten as it is pasted, and undoing that has crashed apps.
    @MainActor
    func testUndoAfterPastingALink() {
        UIPasteboard.general.string = "mealplanner://join/K7M2PQ"
        let (app, field) = openGallery()
        field.tap()
        paste(into: field, in: app)
        assertValue(of: field, is: "K7M2PQ")
        app.typeKey("z", modifierFlags: .command)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(app.state, .runningForeground)
        let value = field.value as? String ?? ""
        XCTAssertTrue(value == "K7M2PQ" || value.isEmpty, "Undo left \(value)")
    }

    /// A long press on the focused field, then Paste.
    @MainActor
    private func paste(into field: XCUIElement, in app: XCUIApplication) {
        _ = waitUntilStill(field)
        field.press(forDuration: 1.2)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "No Paste in the menu")
        paste.tap()
    }

    @MainActor
    private func openGallery() -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-gallery"]
        app.launch()
        let field = app.textFields["Gallery code"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        reveal(field, in: app)
        return (app, field)
    }

    /// Waits, then fails with what the field holds. An empty field has no value of its own.
    @MainActor
    private func assertValue(of field: XCUIElement, is want: String, line: UInt = #line) {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", want), object: field)
        if XCTWaiter().wait(for: [matches], timeout: 5) != .completed {
            XCTFail("The field holds \(String(describing: field.value)), not \(want)", line: line)
        }
    }
}
