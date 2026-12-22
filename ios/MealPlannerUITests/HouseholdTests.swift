import XCTest

/// Starting and joining a household, keeping a picture of each screen.
/// `-signedIn` swaps in services that never use the network.
final class HouseholdTests: XCTestCase {
    private let link = URL(string: "mealplanner://join/K7M2PQ")!
    private let help = "Joining someone? Ask them for the 6-character code from their Family tab."

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testJoinLight() {
        walkThrough("light", appearance: .light)
    }

    @MainActor
    func testJoinDark() {
        walkThrough("dark", appearance: .dark)
    }

    @MainActor
    func testJoinDarkAtLargestTextSize() {
        walkThrough("dark-ax5", appearance: .dark, contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor
    func testStartingAHousehold() {
        let app = XCUIApplication()
        app.launchArguments = ["-signedIn", "none"]
        app.launch()
        let start = app.buttons["Start a new household"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.staticTexts["Setup"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func walkThrough(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let app = launch(["-signedIn", "none"], appearance: appearance, contentSize: contentSize)

        let start = app.buttons["Start a new household"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        waitForAppearance(appearance, beside: app.staticTexts["Set up your household"])
        capture("\(name)-create-or-join", app: app,
                top: app.staticTexts["Set up your household"], downTo: app.staticTexts[help])

        let withCode = app.buttons["Join with a code"]
        reveal(withCode, in: app)
        withCode.tap()
        let title = app.staticTexts["Join with a code"]
        let back = app.buttons["Back"]
        let code = app.textFields["Invite code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        capture("\(name)-join-empty", app: app, top: title, downTo: back)

        reveal(code, in: app)
        code.tap()
        code.typeText("O0O0O0\n")
        let refused = app.staticTexts["That code doesn't work. Check it, or ask for a new one."]
        XCTAssertTrue(refused.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard hides the error")
        capture("\(name)-join-error", app: app, top: title, downTo: back)

        reveal(back, in: app)
        back.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))

        // A link opens the join screen, filled in. Through the system: `app.open` relaunches the app.
        XCUIDevice.shared.system.open(link)
        XCTAssertTrue(code.waitForExistence(timeout: 10), "The link did not open the join screen")
        XCTAssertEqual(code.value as? String, "K7M2PQ")
        capture("\(name)-join-prefilled", app: app, top: title, downTo: back)

        let join = app.buttons["Join"]
        reveal(join, in: app)
        join.tap()
        let question = app.staticTexts["Which of these is you?"]
        let notListed = app.buttons["I'm not on the list"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sam"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Alex"].exists)
        XCTAssertFalse(app.buttons["Mia"].exists, "A child is offered")
        capture("\(name)-which-is-you", app: app, top: question, downTo: notListed)

        reveal(notListed, in: app)
        notListed.tap()
        XCTAssertTrue(app.staticTexts["Ready"].waitForExistence(timeout: 5))

        // In a household now, so a link has nothing to do.
        XCUIDevice.shared.system.open(link)
        let alert = app.alerts["You're already in a household."]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        add(screenshot(named: "\(name)-already-01"))
        alert.buttons["OK"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Ready"].exists)
    }

    @MainActor
    func testLoadFailedLight() {
        loadFailed("light", appearance: .light)
    }

    @MainActor
    func testLoadFailedDark() {
        loadFailed("dark", appearance: .dark)
    }

    @MainActor
    func testLoadFailedDarkAtLargestTextSize() {
        loadFailed("dark-ax5", appearance: .dark, contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor
    private func loadFailed(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let app = launch(["-signedIn", "offline"], appearance: appearance, contentSize: contentSize)
        let message = app.staticTexts["You're offline. Check your connection and try again."]
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        waitForAppearance(appearance, beside: app.staticTexts["Meal Planner"])
        let again = app.buttons["Try again"]
        capture("\(name)-load-failed", app: app, top: app.staticTexts["Meal Planner"], downTo: again)

        reveal(again, in: app)
        again.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
    }
}
