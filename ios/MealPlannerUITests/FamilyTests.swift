import XCTest

/// The four tabs, and the family round their table.
final class FamilyTests: XCTestCase {
    private let largest = "UICTContentSizeCategoryAccessibilityXXXL"
    private let later = "You'll be able to change your family's details in a later version."

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        turnOnItsSideIfAsked()
    }

    /// The Family tab of one of the offline households.
    @MainActor
    private func open(
        _ scenario: String, appearance: XCUIDevice.Appearance = .light, contentSize: String? = nil
    ) -> XCUIApplication {
        let app = launch(["-signedIn", scenario], appearance: appearance, contentSize: contentSize)
        openFamily(in: app)
        return app
    }

    /// Everyone on the page, by what VoiceOver says of them.
    @MainActor
    private func people(in app: XCUIApplication) -> XCUIElementQuery {
        app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", ".+, .+(no allergies|allergies: .+|allergies not read)"))
    }

    @MainActor
    private func assertShows(_ expected: [String], in app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[expected[0]].waitForExistence(timeout: 10), "Nobody is there", line: line)
        // In family order too.
        XCTAssertEqual(people(in: app).allElementsBoundByIndex.map(\.label), expected, line: line)
    }

    private let four = [
        "Sam, you, teen or adult, no allergies",
        "Alex, teen or adult, vegetarian, no allergies",
        "Leo, age 4 to 6, allergies: nuts",
        "Mia, toddler, allergies: dairy",
    ]

    // MARK: The tabs

    @MainActor
    func testTheFourTabs() {
        fourTabs(appearance: .light, contentSize: nil, name: "light")
    }

    @MainActor
    func testTheFourTabsDark() {
        fourTabs(appearance: .dark, contentSize: nil, name: "dark")
    }

    @MainActor
    func testTheFourTabsAtTheLargestTextSize() {
        fourTabs(appearance: .light, contentSize: largest, name: "ax5")
    }

    @MainActor
    private func fourTabs(appearance: XCUIDevice.Appearance, contentSize: String?, name: String) {
        let app = launch(["-signedIn", "familyme"], appearance: appearance, contentSize: contentSize)
        waitForWeek(in: app)
        // Before anything is tapped, as a tap in a sidebar that lies over the page puts it away.
        XCTAssertGreaterThan(app.scrollViews.staticTexts["Week"].frame.minX, pageLeft(in: app), "It opens covered")
        for (title, heading, line) in [
            ("Week", "Your family is set up", "Weekly plans arrive in the next build."),
            ("Shop", "Nothing to buy yet", "Your shopping list arrives with weekly plans."),
            ("Recipes", "No recipes yet", "They arrive in a later build."),
        ] {
            tab(title, in: app).tap()
            XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5), "\(title) did not come up")
            XCTAssertTrue(app.staticTexts[line].exists)
            let inPage = app.scrollViews.staticTexts[title]
            XCTAssertTrue(inPage.exists)
            XCTAssertGreaterThan(inPage.frame.minX, pageLeft(in: app), "\(title) is under the sidebar")
            _ = waitUntilStill(app.staticTexts[heading])
            add(screenshot(named: "tab-\(title.lowercased())-\(name)"))
            assertScrollsClearOfTabBar(app.staticTexts[line], in: app)
        }
        tab("Family", in: app).tap()
        XCTAssertTrue(app.staticTexts[four[0]].waitForExistence(timeout: 5))
    }

    // MARK: The page

    @MainActor
    func testTheFamilyRoundTheTable() {
        let app = open("familyme")
        assertShows(four, in: app)
        XCTAssertTrue(app.staticTexts[later].exists)
        _ = waitUntilStill(app.staticTexts[four[0]])
        add(screenshot(named: "family-four"))

        // What these open is not built yet.
        for button in ["Menu", "Invite another adult"] {
            XCTAssertTrue(app.buttons[button].isHittable, "\(button) can't be tapped")
            XCTAssertGreaterThanOrEqual(app.buttons[button].frame.height, 44)
            app.buttons[button].tap()
        }
        assertShows(four, in: app)
        XCTAssertFalse(app.buttons["Try again"].exists)
        XCTAssertFalse(app.buttons["Choose"].exists)
        assertNobodyOverlaps(count: 4, in: app)
        assertScrollsClearOfTabBar(app.staticTexts[later], in: app)
    }

    @MainActor
    func testTheFamilyRoundTheTableDark() {
        let app = open("familyme", appearance: .dark)
        assertShows(four, in: app)
        _ = waitUntilStill(app.staticTexts[four[0]])
        add(screenshot(named: "family-four-dark"))
    }

    /// Not an empty table, and never "No allergies", before they have been read. After that whoever was
    /// there stays there while they are read again: pulled down, and back from another app.
    @MainActor
    func testWhatIsThereWhileTheyAreRead() {
        let app = launch(["-signedIn", "familyme", "-holdCalls"], appearance: .light, contentSize: nil)
        openFamily(in: app)
        XCTAssertTrue(app.activityIndicators["Loading"].waitForExistence(timeout: 5))
        XCTAssertEqual(people(in: app).count, 0)
        XCTAssertFalse(app.staticTexts["We couldn't read your family"].exists)
        XCTAssertFalse(app.buttons["Invite another adult"].exists)
        XCTAssertTrue(app.buttons["Menu"].exists)
        add(screenshot(named: "family-loading"))
        releaseCall()
        assertShows(four, in: app)

        let sam = app.staticTexts[four[0]]
        let rest = waitUntilStill(sam)
        let invite = app.buttons["Invite another adult"]
        sam.press(forDuration: 0.05, thenDragTo: invite, withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertGreaterThan(waitUntilStill(sam).minY, rest.minY, "It is not reading them again")
        assertShows(four, in: app)
        add(screenshot(named: "family-pulled"))
        releaseCall()
        let isBack = expectation(for: NSPredicate { _, _ in sam.frame == rest }, evaluatedWith: nil)
        wait(for: [isBack], timeout: 10)

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(sam.waitForExistence(timeout: 5))
        assertShows(four, in: app)
        releaseCall()
        assertShows(four, in: app)
    }

    @MainActor
    func testNobodyIsMarkedAsYou() {
        let app = open("family")
        assertShows(["Sam, teen or adult, no allergies"] + four.dropFirst(), in: app)
        XCTAssertTrue(app.staticTexts["Which of these is you?"].exists)
        let choose = app.buttons["Choose"]
        _ = waitUntilStill(choose)
        add(screenshot(named: "family-which-is-you"))
        XCTAssertGreaterThanOrEqual(choose.frame.height, 44)
        choose.tap()
        XCTAssertTrue(app.staticTexts["Which of these is you?"].exists)
        assertNobodyOverlaps(count: 4, in: app)
        assertScrollsClearOfTabBar(app.staticTexts[later], in: app)
    }

    /// Leo has one that this version doesn't know.
    @MainActor
    func testAnAllergyThatIsNotKnownIsNeverNone() {
        let app = open("familynew")
        let notRead = "Leo, age 4 to 6, allergies not read"
        let shown = [four[0], four[1], notRead, four[3]]
        assertShows(shown, in: app)
        XCTAssertTrue(app.staticTexts["We couldn't read everyone's allergies."].exists)
        XCTAssertFalse(app.buttons["Choose"].exists)
        _ = waitUntilStill(app.staticTexts[notRead])
        add(screenshot(named: "family-not-read"))

        app.buttons["Try again"].tap()
        assertShows(shown, in: app)
        XCTAssertTrue(app.staticTexts["We couldn't read everyone's allergies."].exists)
        for person in people(in: app).allElementsBoundByIndex where person.label.hasPrefix("Leo") {
            XCTAssertFalse(person.label.localizedCaseInsensitiveContains("no allergies"))
        }
    }

    @MainActor
    func testTheyCouldNotBeRead() {
        couldNotBeRead(contentSize: nil, name: "family-failed")
    }

    @MainActor
    func testTheyCouldNotBeReadAtTheLargestTextSize() {
        couldNotBeRead(contentSize: largest, name: "family-failed-ax5")
    }

    @MainActor
    private func couldNotBeRead(contentSize: String?, name: String) {
        let app = open("familyfails", contentSize: contentSize)
        let heading = app.staticTexts["We couldn't read your family"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You're offline. Check your connection and try again."].firstMatch.exists)
        XCTAssertEqual(people(in: app).count, 0)
        XCTAssertTrue(app.buttons["Menu"].exists)
        _ = waitUntilStill(heading)
        add(screenshot(named: name))

        let again = app.buttons["Try again"]
        assertScrollsClearOfTabBar(again, in: app)
        add(screenshot(named: "\(name)-end"))
        again.tap()
        assertShows(four, in: app)
        XCTAssertFalse(heading.exists)
    }

    // MARK: Large families, long names and large text

    /// Two with three allergies or more, one of them with all seven.
    @MainActor
    func testNineWithEveryAllergy() {
        let app = open("familynine")
        assertShows([
            four[0], four[1], four[2], four[3],
            "Ivy, age 7 to 10, no allergies",
            "Noah, age 11 to 14, allergies: gluten, egg, sesame",
            "Grandma, teen or adult, no allergies",
            "Grandad, teen or adult, allergies: gluten, dairy, egg, fish, nuts, sesame, soy",
            "Rose, toddler, no allergies",
        ], in: app)
        _ = waitUntilStill(app.staticTexts[four[0]])
        assertNobodyOverlaps(count: 9, in: app)
        add(screenshot(named: "family-nine"))
        assertScrollsClearOfTabBar(app.buttons["Invite another adult"], in: app)
        app.buttons["Invite another adult"].tap()
        assertScrollsClearOfTabBar(app.staticTexts[later], in: app)
        add(screenshot(named: "family-nine-end"))
        assertNobodyOverlaps(count: 9, in: app)
    }

    /// Where it is too wide for a place, as on an iPhone. On an iPad it has room at the table.
    @MainActor
    func testALongNameMakesAList() {
        let app = open("familylong")
        assertShows([
            four[0], "Christopherson, teen or adult, vegetarian, no allergies", four[2], four[3],
        ], in: app)
        _ = waitUntilStill(app.staticTexts[four[0]])
        add(screenshot(named: "family-list"))
        if UIDevice.current.userInterfaceIdiom == .pad {
            assertNobodyOverlaps(count: 4, in: app)
        } else {
            assertIsAList(count: 4, in: app)
        }
        XCTAssertTrue(app.buttons["Menu"].isHittable)
        assertScrollsClearOfTabBar(app.buttons["Invite another adult"], in: app)
    }

    @MainActor
    func testTheLargestTextIsAList() {
        let app = open("familynine", contentSize: largest)
        XCTAssertTrue(app.staticTexts[four[0]].waitForExistence(timeout: 10))
        assertIsAList(count: 9, in: app)
        let invite = app.buttons["Invite another adult"]
        capture("family-list-ax5", app: app, top: app.staticTexts["Family"].firstMatch, downTo: invite)
        assertScrollsClearOfTabBar(invite, in: app)
        add(screenshot(named: "family-list-ax5-end"))
    }

    @MainActor
    func testNobodyIsMarkedAsYouAtTheLargestTextSize() {
        let app = open("family", contentSize: largest)
        let question = app.staticTexts["Which of these is you?"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        _ = waitUntilStill(question)
        add(screenshot(named: "family-which-is-you-ax5"))
        let choose = app.buttons["Choose"]
        reveal(choose, in: app)
        choose.tap()
        assertIsAList(count: 4, in: app)
    }

    /// Nobody's place touches another, the edges or the sheet.
    @MainActor
    private func assertNobodyOverlaps(count: Int, in app: XCUIApplication, line: UInt = #line) {
        let frames = people(in: app).allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(frames.count, count, line: line)
        let invite = app.buttons["Invite another adult"].frame
        let left = pageLeft(in: app)
        for (index, frame) in frames.enumerated() {
            XCTAssertGreaterThanOrEqual(frame.minX, left + 8 - 0.5, "Number \(index)", line: line)
            XCTAssertLessThanOrEqual(frame.maxX, app.frame.maxX - 8 + 0.5, "Number \(index)", line: line)
            XCTAssertLessThan(frame.maxY, invite.minY - 20, "Number \(index) is on the sheet", line: line)
            for other in frames.dropFirst(index + 1) {
                XCTAssertFalse(frame.intersects(other), "Number \(index) is on another", line: line)
            }
        }
    }

    /// One under the other, as wide as each other.
    @MainActor
    private func assertIsAList(count: Int, in app: XCUIApplication, line: UInt = #line) {
        let frames = people(in: app).allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(frames.count, count, line: line)
        for (one, next) in zip(frames, frames.dropFirst()) {
            XCTAssertEqual(one.minX, next.minX, accuracy: 1, line: line)
            XCTAssertLessThanOrEqual(one.maxY, next.minY + 0.5, line: line)
        }
    }

    /// While it is turned with the page up, everyone stays clear of the sidebar and of each other.
    @MainActor
    func testTurningAnIPad() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        for (first, second) in [(UIDeviceOrientation.portrait, UIDeviceOrientation.landscapeLeft),
                                (.landscapeLeft, .portrait)] {
            XCUIDevice.shared.orientation = first
            let app = open("familyme")
            assertShows(four, in: app)
            for (number, orientation) in [first, second, first].enumerated() {
                XCUIDevice.shared.orientation = orientation
                let isUpright = orientation == .portrait
                let hasTurned = expectation(for: NSPredicate { _, _ in
                    (app.frame.width < app.frame.height) == isUpright
                }, evaluatedWith: nil)
                wait(for: [hasTurned], timeout: 10)
                _ = waitUntilStill(app.staticTexts[four[0]])
                add(screenshot(named: "family-turned-from-\(first.rawValue)-\(number)"))
                assertNobodyOverlaps(count: 4, in: app)
            }
        }
    }

    // MARK: From setup

    /// What was answered in setup is what the tab then shows.
    @MainActor
    func testTheFamilyFromSetupIsOnTheFamilyTab() {
        let app = launch(["-signedIn", "setup", "-setupDraft", "four"], appearance: .light, contentSize: nil)
        XCTAssertTrue(app.buttons["That's everyone"].waitForExistence(timeout: 10))
        answerTheRest(in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        plan.tap()
        openFamily(in: app)
        // Alex eats meat in this one.
        assertShows([four[0], "Alex, teen or adult, no allergies", four[2], four[3]], in: app)
        XCTAssertFalse(app.buttons["Choose"].exists, "It does not know which is them")
        _ = waitUntilStill(app.staticTexts[four[0]])
        add(screenshot(named: "family-from-setup"))
    }
}
