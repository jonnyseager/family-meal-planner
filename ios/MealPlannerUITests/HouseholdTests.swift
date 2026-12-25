import XCTest

/// Starting and joining a household, keeping a picture of each screen.
/// `-signedIn` swaps in services that never use the network.
final class HouseholdTests: XCTestCase {
    private let link = URL(string: "mealplanner://join/K7M2PQ")!
    private let wrongAccount = "Wrong account? Sign out"
    private let offline = "You're offline. Check your connection and try again."
    private let help = "Joining someone? Ask them for the 6-character code from their Family tab."

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        turnOnItsSideIfAsked()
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

    /// Joined, but the household could not be read just afterwards.
    @MainActor
    func testJoinedButNotReadLight() {
        let app = launch(["-signedIn", "unread"], appearance: .light, contentSize: nil)
        XCTAssertTrue(app.buttons["Start a new household"].waitForExistence(timeout: 10))
        waitForAppearance(.light, beside: app.staticTexts["Set up your household"])

        XCUIDevice.shared.system.open(link)
        let code = app.textFields["Invite code"]
        XCTAssertTrue(code.waitForExistence(timeout: 10), "The link did not open the join screen")
        let join = app.scrollViews.buttons["Join"]
        reveal(join, in: app)
        join.tap()

        let joined = app.staticTexts["You've joined"]
        XCTAssertTrue(joined.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["You're offline. Check your connection and try again."].firstMatch.exists)
        let again = app.buttons["Try again"]
        capture("light-joined-not-read", app: app, top: joined, downTo: again)

        reveal(again, in: app)
        again.tap()
        XCTAssertTrue(app.staticTexts["Which of these is you?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sam"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Alex"].exists)
    }

    @MainActor
    func testStartingAHousehold() {
        let app = XCUIApplication()
        app.launchArguments = ["-signedIn", "none"]
        app.launch()
        let start = app.buttons["Start a new household"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.staticTexts["Let's set up your family"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func walkThrough(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let app = launch(["-signedIn", "none"], appearance: appearance, contentSize: contentSize)

        let start = app.buttons["Start a new household"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        waitForAppearance(appearance, beside: app.staticTexts["Set up your household"])
        capture("\(name)-create-or-join", app: app,
                top: app.staticTexts["Set up your household"], downTo: app.buttons[wrongAccount])
        XCTAssertTrue(app.staticTexts[help].exists)

        let withCode = app.buttons["Join with a code"]
        reveal(withCode, in: app)
        withCode.tap()
        let title = app.staticTexts["Join with a code"]
        let back = app.buttons["Back"]
        let code = app.textFields["Invite code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Ask them for the 6-character code from their Family tab."].exists)
        capture("\(name)-join-empty", app: app, top: title, downTo: back)

        // Each query is scoped: with a keyboard up, its Join key answers to "Join" as well.
        let join = app.scrollViews.buttons["Join"]
        reveal(code, in: app)
        code.tap()
        code.typeText("O0O0O0")
        waitForKeyboard(in: app)
        add(screenshot(named: "\(name)-join-keyboard-01"))
        // The keyboard's own key, as a finger does. See `tapKeys` in ScreenHelpers. On an iPad
        // `typeText` sends the keyboard away and back, so the key is waited for until it is still.
        let done = app.keyboards.buttons["Join:"]
        _ = waitUntilStill(done)
        done.tap()
        let refused = app.staticTexts["That code doesn't work. Check it, or ask for a new one."].firstMatch
        XCTAssertTrue(refused.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard hides the error")
        capture("\(name)-join-error", app: app, top: title, downTo: back)

        // The message is in view with the keyboard up, and editing the code takes it away.
        reveal(code, in: app)
        code.tap()
        waitForKeyboard(in: app)
        if contentSize == nil {
            assertAboveKeyboard(refused, in: app)
        } else {
            bringOnScreen(refused, in: app)
        }
        add(screenshot(named: "\(name)-join-error-keyboard-01"))
        app.keyboards.keys["delete"].tap()
        XCTAssertTrue(refused.waitForNonExistence(timeout: 5), "The message stayed")
        XCTAssertEqual(code.value as? String, "O0O0O")

        reveal(back, in: app)
        back.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))

        // A link opens the join screen, filled in. Through the system: `app.open` relaunches the app.
        XCUIDevice.shared.system.open(link)
        XCTAssertTrue(code.waitForExistence(timeout: 10), "The link did not open the join screen")
        XCTAssertEqual(code.value as? String, "K7M2PQ")
        capture("\(name)-join-prefilled", app: app, top: title, downTo: back)

        reveal(join, in: app)
        join.tap()
        let question = app.staticTexts["Which of these is you?"]
        let notListed = app.buttons["I'm not on the list"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sam"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Alex"].exists)
        XCTAssertFalse(app.buttons["Mia"].exists, "A child is offered")
        capture("\(name)-which-is-you", app: app, top: question, downTo: notListed)
        if appearance == .light {
            // The traybake's rim.
            assertDish(at: CGPoint(x: 146, y: 600), in: app)
        }

        reveal(notListed, in: app)
        notListed.tap()
        waitForWeek(in: app)

        // In a household now, so a link has nothing to do.
        XCUIDevice.shared.system.open(link)
        let alert = app.alerts["You're already in a household."]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        add(screenshot(named: "\(name)-already-01"))
        alert.buttons["OK"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        waitForWeek(in: app)
    }

    // MARK: Wrong account

    @MainActor
    private func open(_ arguments: [String]) -> XCUIApplication {
        let app = launch(["-signedIn"] + arguments, appearance: .light, contentSize: nil)
        XCTAssertTrue(app.buttons["Start a new household"].waitForExistence(timeout: 10))
        waitForAppearance(.light, beside: app.staticTexts["Set up your household"])
        return app
    }

    @MainActor
    private func assertSignedOut(_ app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(app.buttons["Email me a code"].waitForExistence(timeout: 10), "They are signed in", line: line)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "Something was said", line: line)
    }

    /// With nothing to lose, it just does it. This is the way to sign out from setup too.
    @MainActor
    func testSigningOutFromTheStart() {
        let app = open(["none"])
        app.buttons["Start a new household"].tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
        let back = app.buttons["Back"]
        _ = waitUntilStill(back)
        back.tap()
        XCTAssertTrue(app.alerts["Go back to the start?"].waitForExistence(timeout: 5))
        answer("Clear and go back", in: app)

        let signOut = app.buttons[wrongAccount]
        XCTAssertTrue(signOut.waitForExistence(timeout: 10))
        reveal(signOut, in: app)
        XCTAssertGreaterThanOrEqual(signOut.frame.height, 44)
        signOut.tap()
        assertSignedOut(app)
    }

    /// The household went by itself while they were setting it up, so their answers were kept.
    @MainActor
    func testSigningOutFromTheStartWithAnswersOnThePhone() {
        let app = open(["none", "-setupDraft", "four"])
        let signOut = app.buttons[wrongAccount]
        let question = "Sign out of Meal Planner on this device?"
        for answer in ["Cancel", "Sign out"] {
            reveal(signOut, in: app)
            signOut.tap()
            assertAlert(
                question, saying: "The answers you've given so far will be cleared.", buttons: ["Sign out", "Cancel"],
                in: app
            )
            _ = waitUntilStill(app.alerts[question])
            if answer == "Cancel" { add(screenshot(named: "start-sign-out-asked")) }
            self.answer(answer, in: app)
            if answer == "Cancel" { XCTAssertTrue(signOut.isEnabled) }
        }
        assertSignedOut(app)
    }

    /// On an iPhone it is where "Back" was on the screen for a code, and nothing is asked first.
    @MainActor
    func testADoubleTapOnBackDoesNotSignThemOut() throws {
        let app = open(["none"])
        let (signOut, join) = (app.buttons[wrongAccount], app.buttons["Join with a code"])
        XCTAssertTrue(signOut.exists)
        reveal(join, in: app)
        join.tap()
        let back = app.buttons["Back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        _ = waitUntilStill(back)
        try touchTwice(back, at: CGVector(dx: 0.5, dy: 0.5), in: app)
        XCTAssertFalse(app.buttons["Email me a code"].waitForExistence(timeout: 4), "They were signed out")
        XCTAssertTrue(join.exists && signOut.isEnabled)
    }

    @MainActor
    func testSigningOutFromTheStartThatFails() {
        let app = open(["nonestuck", "-holdCalls"])
        let (signOut, start, join) = (
            app.buttons[wrongAccount], app.buttons["Start a new household"], app.buttons["Join with a code"]
        )
        reveal(signOut, in: app)
        signOut.tap()
        let busy = app.buttons["Signing out"]
        XCTAssertTrue(busy.waitForExistence(timeout: 5), "It does not show that it is signing out")
        add(screenshot(named: "start-signing-out"))
        for button in [busy, start, join] {
            XCTAssertFalse(button.isEnabled, "\(button) responds while they sign out")
            let frame = button.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
        XCTAssertTrue(busy.exists)
        releaseCall()
        assertAlert("We couldn't sign you out", saying: offline, buttons: ["OK"], in: app)
        _ = waitUntilStill(app.alerts["We couldn't sign you out"])
        add(screenshot(named: "start-sign-out-failed"))
        answer("OK", in: app)
        XCTAssertTrue(signOut.isEnabled && start.isEnabled)
        reveal(join, in: app)
        join.tap()
        XCTAssertTrue(app.textFields["Invite code"].waitForExistence(timeout: 5))
        XCTAssertFalse(signOut.exists, "It is on the join screen too")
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

    @MainActor
    func testFourAdultsLight() {
        fourAdults("light", appearance: .light)
    }

    @MainActor
    func testFourAdultsDark() {
        fourAdults("dark", appearance: .dark)
    }

    @MainActor
    func testFourAdultsDarkAtLargestTextSize() {
        fourAdults("dark-ax5", appearance: .dark, contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    /// More adults than fit beside the dishes, one with a long name, and linking fails.
    @MainActor
    private func fourAdults(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let app = launch(["-signedIn", "crowd"], appearance: appearance, contentSize: contentSize)
        let question = app.staticTexts["Which of these is you?"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        let people = ["Sam", "Alex", "Grandma and Grandad", "Mia"].map { app.buttons[$0] }
        for person in people {
            XCTAssertTrue(person.waitForExistence(timeout: 5), "\(person) is missing")
        }
        waitForAppearance(appearance, beside: question)
        let notListed = app.buttons["I'm not on the list"]
        capture("\(name)-four-adults", app: app, top: question, downTo: notListed)

        for person in people {
            reveal(person, in: app)
        }
        reveal(notListed, in: app)

        if UIDevice.current.userInterfaceIdiom == .pad && name == "light" {
            addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
            XCUIDevice.shared.orientation = .landscapeLeft
            _ = waitUntilStill(question)
            add(screenshot(named: "\(name)-four-adults-side-01"))
            XCUIDevice.shared.orientation = restingOrientation
            _ = waitUntilStill(question)
        }

        // From the top, so that the error starts out of sight where the list is long.
        scrollToTop(app, top: question)
        let alex = people[1]
        reveal(alex, in: app)
        alex.tap()
        let failed = app.staticTexts["You're offline. Check your connection and try again."].firstMatch
        XCTAssertTrue(failed.waitForExistence(timeout: 5))
        XCTAssertTrue(app.frame.contains(waitUntilStill(failed)), "The new error was not scrolled into view")
        bringOnScreen(failed, in: app)
        add(screenshot(named: "\(name)-four-adults-error-01"))
    }

    @MainActor
    func testListFailedLight() {
        let app = launch(["-signedIn", "nolist"], appearance: .light, contentSize: nil)
        let message = app.staticTexts["You're offline. Check your connection and try again."].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        let question = app.staticTexts["Which of these is you?"]
        waitForAppearance(.light, beside: question)
        let again = app.buttons["Try again"]
        let notListed = app.buttons["I'm not on the list"]
        capture("light-list-failed", app: app, top: question, downTo: notListed)

        reveal(again, in: app)
        again.tap()
        XCTAssertTrue(app.buttons["Sam"].waitForExistence(timeout: 5), "Trying again did not list Sam")
        XCTAssertTrue(app.buttons["Alex"].exists, "Trying again did not list Alex")

        // Afresh, for the way out that the failed sheet has.
        app.terminate()
        app.launch()
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        reveal(notListed, in: app)
        notListed.tap()
        waitForWeek(in: app)
    }

    /// Opened offline, then back on line for an adult who is in no household.
    @MainActor
    func testReconnectingLight() {
        let app = launch(["-signedIn", "reconnects"], appearance: .light, contentSize: nil)
        let message = app.staticTexts["You're offline. Check your connection and try again."]
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        waitForAppearance(.light, beside: app.staticTexts["Meal Planner"])
        let again = app.buttons["Try again"]
        reveal(again, in: app)
        again.tap()

        let question = app.staticTexts["Set up your household"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        _ = waitUntilStill(question)
        add(screenshot(named: "light-reconnecting"))
        // The porridge's rim.
        assertDish(at: CGPoint(x: 241, y: 507), in: app)
    }
}
