import XCTest

/// The notices owed when setup answers are thrown away unsent, keeping a picture of each.
/// `-setupDraft` leaves answers behind and `-keepsAnswers` is the next launch finding what the
/// last one left. Nothing here uses the network.
final class SetupNoticeTests: XCTestCase {
    private let signedOut = "We cleared the answers you'd given, to keep them private. "
        + "Sign in again, then check everyone's allergies."
    private let alreadySetUp = "We kept those answers, not the ones you just gave. Check everyone's allergies."

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        turnOnItsSideIfAsked()
    }

    @MainActor
    func testSignedOutPartWayIsSaidOnce() {
        let app = launch(["-signedOut", "-setupDraft", "four"])
        let notice = app.alerts["You were signed out"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertTrue(notice.staticTexts[signedOut].exists)
        add(screenshot(named: "notice-signed-out"))
        notice.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-signedOut", "-keepsAnswers"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Meal Planner"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "It was said again")
    }

    @MainActor
    func testAlreadySetUpIsSaidUntilOKIsTapped() {
        let app = launch(["-signedIn", "family", "-setupDraft", "four"])
        let notice = app.alerts["Your family was already set up"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertTrue(notice.staticTexts[alreadySetUp].exists)
        add(screenshot(named: "notice-already-set-up"))

        // Closed without OK.
        app.terminate()
        app.launchArguments = ["-signedIn", "family", "-keepsAnswers"]
        app.launch()
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "Closing the app lost the notice")
        add(screenshot(named: "notice-already-set-up-again"))
        notice.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))

        app.terminate()
        app.launch()
        waitForWeek(in: app)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "It was said again")
    }

    /// Another adult finished first, so none of these answers were kept.
    @MainActor
    func testTheFamilyWasAlreadySetUp() {
        let app = launch(["-signedIn", "setupexists", "-setupDraft", "four"])
        XCTAssertTrue(app.buttons["That's everyone"].waitForExistence(timeout: 10))
        answerTheRest(in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        plan.tap()

        let notice = app.alerts["Your family was already set up"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertTrue(notice.staticTexts[alreadySetUp].exists)
        // Over the page that has the allergies it asks them to check.
        let sam = app.staticTexts["Sam, teen or adult, no allergies"]
        XCTAssertTrue(sam.waitForExistence(timeout: 10), "It is not over the Family tab")
        add(screenshot(named: "notice-after-plan-my-week"))
        notice.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertTrue(sam.isHittable)
        add(screenshot(named: "notice-after-plan-my-week-read"))
    }

    /// A link opened over the notice has its own alert, and the notice comes back after it.
    @MainActor
    func testTheNoticeComesBackAfterTheOtherAlert() {
        let app = launch(["-signedIn", "family", "-setupDraft", "four"])
        let notice = app.alerts["Your family was already set up"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))

        XCUIDevice.shared.system.open(URL(string: "mealplanner://join/K7M2PQ")!)
        let other = app.alerts["You're already in a household."]
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        other.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5), "The notice did not come back")
        notice.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
    }

    /// The other way round: a link that opens the app has its alert first, then the notice.
    @MainActor
    func testTheNoticeFollowsTheAlertFromALinkThatOpenedTheApp() {
        let app = XCUIApplication()
        app.launchArguments = ["-signedIn", "family", "-setupDraft", "four"]
        app.open(URL(string: "mealplanner://join/K7M2PQ")!)
        let other = app.alerts["You're already in a household."]
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        let notice = app.alerts["Your family was already set up"]
        XCTAssertFalse(notice.exists)
        other.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5), "The notice did not follow")
        XCTAssertFalse(other.exists)
        notice.buttons["OK"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "An alert came back")
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }
}
