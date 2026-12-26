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

        for button in ["Menu", "Invite another adult"] {
            XCTAssertTrue(app.buttons[button].isHittable, "\(button) can't be tapped")
            XCTAssertGreaterThanOrEqual(app.buttons[button].frame.height, 44)
        }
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

    /// Each time its tab is opened, which shows once the first read has failed.
    @MainActor
    func testTheyAreReadAgainWhenTheTabIsOpenedAgain() {
        let app = open("familyfails")
        let heading = app.staticTexts["We couldn't read your family"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        tab("Week", in: app).tap()
        waitForWeek(in: app)
        tab("Family", in: app).tap()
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
        assertIsAList(count: 4, in: app)
    }

    /// Nobody's place touches another, the edges or the sheet.
    @MainActor
    private func assertNobodyOverlaps(count: Int, in app: XCUIApplication, line: UInt = #line) {
        let frames = people(in: app).allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(frames.count, count, line: line)
        let invite = app.buttons["Invite another adult"].frame
        let (left, right) = (pageLeft(in: app), app.windows.firstMatch.frame.maxX)
        for (index, frame) in frames.enumerated() {
            XCTAssertGreaterThanOrEqual(frame.minX, left + 8 - 0.5, "Number \(index)", line: line)
            XCTAssertLessThanOrEqual(frame.maxX, right - 8 + 0.5, "Number \(index)", line: line)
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
                turn(app, to: orientation)
                add(screenshot(named: "family-turned-from-\(first.rawValue)-\(number)"))
                assertNobodyOverlaps(count: 4, in: app)
            }
        }
    }

    @MainActor
    private func turn(_ app: XCUIApplication, to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        let isUpright = orientation == .portrait
        let hasTurned = expectation(for: NSPredicate { _, _ in
            (app.frame.width < app.frame.height) == isUpright
        }, evaluatedWith: nil)
        wait(for: [hasTurned], timeout: 10)
        _ = waitUntilStill(app.staticTexts[four[0]])
    }

    /// A window wider than it is tall can still be too narrow for a sidebar beside the page. The whole of an
    /// 11-inch iPad is, held upright, so there no window has one.
    @MainActor
    func testAWideShortWindowOnAnIPad() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        XCUIDevice.shared.orientation = .portrait
        let app = open("familyme")
        addTeardownBlock { @MainActor in self.fillScreen(with: app) }
        assertShows(four, in: app)
        let window = resizeWindow(of: app, to: CGSize(width: 810, height: 600))
        XCTAssertGreaterThan(window.width, window.height)
        add(screenshot(named: "family-window-upright"))
        assertNobodyIsCovered(in: app)
    }

    /// The sidebar comes and goes with the room for it beside the page.
    @MainActor
    func testResizingAnIPadsWindow() throws {
        let app = try openOnItsSide()
        let sidebar = app.cells["Family"]
        for (number, (width, isBeside)) in [(1060, true), (1000, false), (1060, true), (800, false)].enumerated() {
            let window = resizeWindow(of: app, to: CGSize(width: width, height: 760))
            XCTAssertEqual(window.width, CGFloat(width), accuracy: 20)
            add(screenshot(named: "family-window-\(number)"))
            XCTAssertEqual(sidebar.exists, isBeside, "\(window.width) wide")
            assertNobodyIsCovered(in: app)
        }
    }

    /// Where there is no room it lies over the page, as whoever brought it out can see. After that it is
    /// there only while it is beside the page.
    @MainActor
    func testASidebarBroughtOutByHand() throws {
        let app = try openOnItsSide()
        let sidebar = app.cells["Family"]
        func bringOut() {
            app.buttons["ToggleSideBar"].firstMatch.tap()
            XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
        }
        func assertIs(_ isBeside: Bool, _ name: String, line: UInt = #line) {
            add(screenshot(named: "family-by-hand-\(name)"))
            XCTAssertEqual(sidebar.exists, isBeside, name, line: line)
            assertNobodyIsCovered(in: app, line: line)
        }

        resizeWindow(of: app, to: CGSize(width: 800, height: 760))
        bringOut()
        resizeWindow(of: app, to: CGSize(width: 1060, height: 760))
        assertIs(true, "then-wide")
        resizeWindow(of: app, to: CGSize(width: 800, height: 760))
        assertIs(false, "then-narrow")
        fillScreen(with: app)

        // Turning comes last. The system's own pull to refresh, though hidden, can be left with an animation
        // that never starts, and then XCTest waits a minute before each thing it does.
        turn(app, to: .portrait)
        assertIs(false, "upright")
        bringOut()
        turn(app, to: .landscapeLeft)
        assertIs(true, "then-on-its-side")
        turn(app, to: .portrait)
        assertIs(false, "then-upright")
    }

    /// With no bar at the top of a narrow window, its own buttons are where the titles are.
    @MainActor
    func testTheTitlesAreClearOfTheWindowsButtons() throws {
        let app = try openOnItsSide()
        for width in [660, 400] as [CGFloat] {
            let window = resizeWindow(of: app, to: CGSize(width: width, height: 760))
            XCTAssertEqual(window.width, width, accuracy: 20)
            let buttons = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "window-controls")).firstMatch.frame
            XCTAssertGreaterThan(buttons.width, 0)
            for name in ["Week", "Shop", "Family", "Recipes"] {
                tab(name, in: app).tap()
                let title = waitUntilStill(app.scrollViews.staticTexts[name].firstMatch)
                add(screenshot(named: "window-\(Int(width))-\(name)"))
                XCTAssertFalse(title.intersects(buttons), "\(name) is under them")
            }
        }
    }

    /// The whole screen of an iPad on its side, which it is again afterwards.
    @MainActor
    private func openOnItsSide() throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        // These run last one first.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = open("familyme")
        addTeardownBlock { @MainActor in
            XCUIDevice.shared.orientation = .landscapeLeft
            self.fillScreen(with: app)
        }
        assertShows(four, in: app)
        return app
    }

    /// Nobody is behind the sidebar, and everyone can be tapped. Someone with only an edge showing counts
    /// as hittable, so it takes both.
    @MainActor
    private func assertNobodyIsCovered(in app: XCUIApplication, line: UInt = #line) {
        assertNobodyOverlaps(count: 4, in: app, line: line)
        for person in people(in: app).allElementsBoundByIndex {
            XCTAssertTrue(person.isHittable, "\(person.label) is covered", line: line)
        }
    }

    // MARK: Inviting another adult

    private let offline = "You're offline. Check your connection and try again."
    private let always = "They'll get the same plan and list, and can change things too."

    /// What is said of the offline invites, which last a week.
    private var worksUntil: String {
        let day = (Date.now + 7 * 24 * 60 * 60).formatted(Date.VerbatimFormatStyle(
            format: "\(weekday: .wide) \(day: .defaultDigits) \(month: .wide)",
            locale: Locale(identifier: "en_GB"), timeZone: .current, calendar: Calendar(identifier: .gregorian)
        ))
        return "This code works until \(day), for one person."
    }

    @MainActor
    private func openInvite(in app: XCUIApplication) {
        let invite = app.buttons["Invite another adult"]
        reveal(invite, in: app)
        invite.tap()
        XCTAssertTrue(sheet(in: app).waitForExistence(timeout: 5), "No sheet came up")
        _ = waitUntilStill(sheetTitle(in: app))
    }

    /// The one on the sheet. The button behind it says the same.
    @MainActor
    private func sheetTitle(in app: XCUIApplication) -> XCUIElement {
        sheet(in: app).staticTexts["Invite another adult"]
    }

    /// Drags the sheet down by its top edge until it has gone. By its words it might only scroll.
    /// On an iPad it is a card in the middle, which a tap beside it closes.
    @MainActor
    private func closeSheet(in app: XCUIApplication) {
        let sheet = sheet(in: app)
        if UIDevice.current.userInterfaceIdiom == .pad {
            sheet.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: -40, dy: 0)).tap()
        } else {
            let start = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
                .withOffset(CGVector(dx: 0, dy: 10))
            // Not off the screen, where nothing is let go.
            let down = app.frame.maxY - 20 - start.screenPoint.y
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: down)), withVelocity: .fast,
                thenHoldForDuration: 0
            )
        }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "The sheet stayed")
    }

    /// The words may change while it is still coming up, and it has to be as tall as the new ones.
    @MainActor
    func testTheInviteIsAsTallAsItsWordsEachTime() {
        let app = open("familytwo")
        for time in 1...4 {
            openInvite(in: app)
            let last = app.staticTexts["That stops the old one working."]
            XCTAssertTrue(last.waitForExistence(timeout: 5))
            _ = waitUntilStill(sheetTitle(in: app))
            add(screenshot(named: "invite-time-\(time)"))
            XCTAssertLessThanOrEqual(last.frame.maxY, sheet(in: app).frame.maxY, "Cut short, time \(time)")
            closeSheet(in: app)
        }
    }

    @MainActor
    func testMakingAnInvite() {
        makeAnInvite(name: "light")
    }

    @MainActor
    func testMakingAnInviteDark() {
        makeAnInvite(appearance: .dark, name: "dark")
    }

    @MainActor
    func testMakingAnInviteAtTheLargestTextSize() {
        makeAnInvite(contentSize: largest, name: "ax5")
    }

    @MainActor
    private func makeAnInvite(
        appearance: XCUIDevice.Appearance = .light, contentSize: String? = nil, name: String
    ) {
        let app = open("familyme", appearance: appearance, contentSize: contentSize)
        openInvite(in: app)
        let make = app.buttons["Make a code"]
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["\(always) We'll make a code for you to send them."].exists)
        add(screenshot(named: "invite-none-\(name)"))
        assertOnTheSheet(make, in: app)
        make.tap()

        let code = app.staticTexts["K7M2PQ"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        _ = waitUntilStill(code)
        add(screenshot(named: "invite-\(name)"))
        XCTAssertFalse(make.exists)
        for words in [always, worksUntil, "That stops the old one working."] {
            assertOnTheSheet(app.staticTexts[words], in: app)
        }
        for button in ["Copy code", "Send invite", "Make a new code"] {
            assertOnTheSheet(app.buttons[button], in: app)
            XCTAssertGreaterThanOrEqual(app.buttons[button].frame.height, 44, button)
        }
        add(screenshot(named: "invite-\(name)-end"))
        XCTAssertTrue(app.staticTexts["That stops the old one working."].frame.maxY <= app.frame.maxY)

        // It is in someone's messages by now, so it is the one that is there.
        scrollSheetToTop(in: app)
        closeSheet(in: app)
        openInvite(in: app)
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertFalse(make.exists)
        XCTAssertTrue(app.buttons["Send invite"].exists)
    }

    /// What scrolls on the sheet that is up. The page behind it has neither of these.
    @MainActor
    private func sheet(in app: XCUIApplication) -> XCUIElement {
        app.scrollViews.containing(NSPredicate(
            format: "label BEGINSWITH %@ OR (elementType == %d AND label == 'Sam')",
            always, XCUIElement.ElementType.button.rawValue
        )).firstMatch
    }

    /// Scrolled to if need be, the whole of it can be seen.
    @MainActor
    private func assertOnTheSheet(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not there", line: line)
        let scroll = sheet(in: app)
        for _ in 0..<10 {
            let (frame, room) = (element.frame, scroll.frame.intersection(app.frame))
            // Taller than there is room for, as the words are in the largest text: to its end is enough.
            if frame.maxY <= room.maxY + 0.5, frame.minY >= room.minY - 0.5 || frame.height > room.height { return }
            let up = frame.maxY > room.maxY
            let middle = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
            let by = min(room.height * 0.4, abs(up ? frame.maxY - room.maxY : room.minY - frame.minY) + 30)
            middle.press(
                forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: up ? -by : by)),
                withVelocity: .slow, thenHoldForDuration: 0.3
            )
        }
        XCTFail("\(element) can't be brought onto the sheet", line: line)
    }

    @MainActor
    private func scrollSheetToTop(in app: XCUIApplication) {
        assertOnTheSheet(sheetTitle(in: app), in: app)
    }

    @MainActor
    func testCopyingTheCode() {
        let app = open("familytwo")
        openInvite(in: app)
        let copy = app.buttons["Copy code"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        let (code, before) = (app.staticTexts["K7M2PQ"], app.staticTexts["K7M2PQ"].frame)
        copy.tap()
        let copied = app.buttons["Copied"]
        XCTAssertTrue(copied.waitForExistence(timeout: 2))
        add(screenshot(named: "invite-copied"))
        XCTAssertEqual(code.frame, before, "It moved")
        XCTAssertTrue(copy.waitForExistence(timeout: 10), "It goes on saying so")
        XCTAssertFalse(copied.exists)
    }

    /// The system's own sheet. Nothing is sent from it.
    @MainActor
    func testSendingTheInvite() {
        let app = open("familytwo")
        openInvite(in: app)
        let send = app.buttons["Send invite"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        send.tap()
        let share = app.otherElements["ActivityListView"]
        XCTAssertTrue(share.waitForExistence(timeout: 20), "Nothing to send it with came up")
        Thread.sleep(forTimeInterval: 1)
        add(screenshot(named: "invite-send"))
    }

    @MainActor
    func testANewCode() {
        let app = open("familytwo")
        openInvite(in: app)
        XCTAssertTrue(app.staticTexts["K7M2PQ"].waitForExistence(timeout: 5))
        app.buttons["Make a new code"].tap()
        XCTAssertTrue(app.staticTexts["W4XR8T"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["K7M2PQ"].exists)
    }

    @MainActor
    func testANewCodeThatFails() {
        newCodeFails(contentSize: nil, name: "invite-failed")
    }

    @MainActor
    func testANewCodeThatFailsAtTheLargestTextSize() {
        newCodeFails(contentSize: largest, name: "invite-failed-ax5")
    }

    @MainActor
    private func newCodeFails(contentSize: String?, name: String) {
        let app = open("familystuck", contentSize: contentSize)
        openInvite(in: app)
        let make = app.buttons["Make a new code"]
        XCTAssertTrue(app.staticTexts["K7M2PQ"].waitForExistence(timeout: 5))
        assertOnTheSheet(make, in: app)
        make.tap()
        let why = app.staticTexts[offline].firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 5))
        assertOnTheSheet(why, in: app)
        add(screenshot(named: name))
        XCTAssertTrue(app.staticTexts["K7M2PQ"].exists)
        XCTAssertTrue(app.buttons["Send invite"].isEnabled)
        assertOnTheSheet(make, in: app)
        XCTAssertTrue(make.isEnabled)
    }

    /// There may well be a code, which making one would stop.
    @MainActor
    func testAnInviteThatCannotBeRead() {
        inviteCannotBeRead(contentSize: nil, name: "invite-unread")
    }

    @MainActor
    func testAnInviteThatCannotBeReadAtTheLargestTextSize() {
        inviteCannotBeRead(contentSize: largest, name: "invite-unread-ax5")
    }

    @MainActor
    private func inviteCannotBeRead(contentSize: String?, name: String) {
        let app = open("familycodefails", contentSize: contentSize)
        openInvite(in: app)
        let (why, again) = (app.staticTexts[offline].firstMatch, app.buttons["Try again"])
        XCTAssertTrue(why.waitForExistence(timeout: 5), "It does not say why")
        _ = waitUntilStill(sheetTitle(in: app))
        assertOnTheSheet(why, in: app)
        assertOnTheSheet(again, in: app)
        XCTAssertGreaterThanOrEqual(again.frame.height, 44)
        add(screenshot(named: name))
        for button in ["Make a code", "Make a new code", "Send invite", "Copy code"] {
            XCTAssertFalse(app.buttons[button].exists, "It offers \"\(button)\"")
        }

        again.tap()
        XCTAssertTrue(app.staticTexts["K7M2PQ"].waitForExistence(timeout: 5), "It was not tried again")
        XCTAssertFalse(why.exists)
        XCTAssertFalse(app.buttons["Make a code"].exists)
    }

    /// While it is being made, the code that is about to stop can't be sent.
    @MainActor
    func testTheOldCodeWhileANewOneIsMade() {
        let app = launch(["-signedIn", "familytwo", "-holdCalls"], appearance: .light, contentSize: nil)
        openFamily(in: app)
        XCTAssertTrue(app.activityIndicators["Loading"].waitForExistence(timeout: 5))
        releaseCall()
        assertShows(four, in: app)
        openInvite(in: app)
        XCTAssertTrue(app.staticTexts["K7M2PQ"].waitForExistence(timeout: 5))
        app.buttons["Make a new code"].tap()
        XCTAssertTrue(app.buttons["Making a code"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send invite"].isEnabled)
        XCTAssertFalse(app.buttons["Copy code"].isEnabled)
        add(screenshot(named: "invite-making"))
        releaseCall()
        XCTAssertTrue(app.staticTexts["W4XR8T"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Send invite"].isEnabled)
    }

    @MainActor
    func testComingBackWithNoCode() {
        comeBackWithNoCode(contentSize: nil, name: "invite-checking")
    }

    @MainActor
    func testComingBackWithNoCodeAtTheLargestTextSize() {
        comeBackWithNoCode(contentSize: largest, name: "invite-checking-ax5")
    }

    /// Another adult may have made one while the app was away, which making one here would stop.
    @MainActor
    private func comeBackWithNoCode(contentSize: String?, name: String) {
        let app = launch(["-signedIn", "familyme", "-holdCalls"], appearance: .light, contentSize: contentSize)
        openFamily(in: app)
        XCTAssertTrue(app.activityIndicators["Loading"].waitForExistence(timeout: 5))
        releaseCall()
        assertShows(four, in: app)
        openInvite(in: app)
        let make = app.buttons["Make a code"]
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        XCTAssertTrue(make.isEnabled)

        XCUIDevice.shared.press(.home)
        app.activate()
        let checking = app.buttons["Checking for a code"]
        XCTAssertTrue(checking.waitForExistence(timeout: 10), "It does not say that it is checking")
        XCTAssertFalse(checking.isEnabled)
        XCTAssertFalse(make.exists)
        _ = waitUntilStill(checking)
        assertOnTheSheet(checking, in: app)
        add(screenshot(named: name))
        // The people behind the sheet are being read again too, and one release is for one call.
        for _ in 0..<5 where !make.exists {
            releaseCall()
            _ = make.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(make.isEnabled)
        XCTAssertFalse(checking.exists)
    }

    // MARK: Signing out and leaving

    @MainActor
    private func chooseInMenu(_ item: String, in app: XCUIApplication) {
        app.buttons["Menu"].tap()
        let choice = app.buttons[item]
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "The menu did not open")
        choice.tap()
    }

    private let signOut = "Sign out of Meal Planner on this device?"
    private let leave = "Leave this household?"

    @MainActor
    func testSigningOut() {
        signingOut(appearance: .light, name: "light")
    }

    @MainActor
    func testSigningOutDark() {
        signingOut(appearance: .dark, name: "dark")
    }

    @MainActor
    private func signingOut(appearance: XCUIDevice.Appearance, name: String) {
        let app = open("familyme", appearance: appearance)
        assertShows(four, in: app)
        app.buttons["Menu"].tap()
        XCTAssertTrue(app.buttons["Leave household"].waitForExistence(timeout: 5))
        _ = waitUntilStill(app.buttons["Leave household"])
        add(screenshot(named: "menu-\(name)"))
        app.buttons["Sign out"].tap()
        assertAlert(
            signOut, saying: "Your family stays saved. Sign in again to see it.", buttons: ["Sign out", "Cancel"],
            in: app
        )
        add(screenshot(named: "sign-out-\(name)"))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        assertShows(four, in: app)

        chooseInMenu("Sign out", in: app)
        XCTAssertTrue(app.alerts[signOut].waitForExistence(timeout: 5))
        app.alerts.buttons["Sign out"].tap()
        XCTAssertTrue(app.buttons["Email me a code"].waitForExistence(timeout: 10))
        // Long enough for a notice that they were signed out to have come up.
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    /// The menu may be the only way out of a family that can't be read.
    @MainActor
    func testSigningOutWithNoFamilyRead() {
        let app = open("familyfails")
        XCTAssertTrue(app.staticTexts["We couldn't read your family"].waitForExistence(timeout: 10))
        chooseInMenu("Sign out", in: app)
        XCTAssertTrue(app.alerts[signOut].waitForExistence(timeout: 5))
        app.alerts.buttons["Sign out"].tap()
        XCTAssertTrue(app.buttons["Email me a code"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testLeavingAsTheOnlyAdult() {
        let app = open("familyme")
        assertShows(four, in: app)
        let words = "You're the only adult in it, so everything saved here will be deleted for good."
        chooseInMenu("Leave household", in: app)
        assertAlert(leave, saying: words, buttons: ["Leave and delete", "Cancel"], in: app)
        add(screenshot(named: "leave-only-adult"))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        assertShows(four, in: app)

        chooseInMenu("Leave household", in: app)
        XCTAssertTrue(app.alerts[leave].waitForExistence(timeout: 5))
        app.alerts.buttons["Leave and delete"].tap()
        XCTAssertTrue(app.staticTexts["Set up your household"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    @MainActor
    func testLeavingOthersBehind() {
        let app = open("familytwo", appearance: .dark)
        assertShows(four, in: app)
        chooseInMenu("Leave household", in: app)
        assertAlert(
            leave, saying: "The other adults keep the plan and the list. You'll need a new code to come back.",
            buttons: ["Leave", "Cancel"], in: app
        )
        add(screenshot(named: "leave-others-dark"))
        app.alerts.buttons["Leave"].tap()
        XCTAssertTrue(app.staticTexts["Set up your household"].waitForExistence(timeout: 10))
    }

    /// The count is waited for, but not for long.
    @MainActor
    func testLeavingWhenTheAdultsAreNotCounted() {
        let app = launch(["-signedIn", "familytwo", "-holdCalls"], appearance: .light, contentSize: nil)
        openFamily(in: app)
        // The family has not been read either.
        XCTAssertTrue(app.activityIndicators["Loading"].waitForExistence(timeout: 5))
        chooseInMenu("Leave household", in: app)
        assertAlert(
            leave, saying: "If you're the only adult in it, everything saved here will be deleted for good.",
            buttons: ["Leave", "Cancel"], in: app
        )
        add(screenshot(named: "leave-unknown"))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testStillInTheHousehold() {
        let app = open("familystuck")
        assertShows(four, in: app)
        chooseInMenu("Leave household", in: app)
        XCTAssertTrue(app.alerts[leave].waitForExistence(timeout: 5))
        app.alerts.buttons["Leave"].tap()
        assertAlert("You're still in this household", saying: offline, buttons: ["OK"], in: app)
        add(screenshot(named: "leave-failed"))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        assertShows(four, in: app)
    }

    @MainActor
    func testSigningOutThatFails() {
        let app = open("familystuck")
        assertShows(four, in: app)
        chooseInMenu("Sign out", in: app)
        XCTAssertTrue(app.alerts[signOut].waitForExistence(timeout: 5))
        app.alerts.buttons["Sign out"].tap()
        assertAlert("We couldn't sign you out", saying: offline, buttons: ["OK"], in: app)
        add(screenshot(named: "sign-out-failed"))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        assertShows(four, in: app)
    }

    /// A slow one, which they have not waited for.
    @MainActor
    func testSigningOutThatFailsOnAnotherTab() {
        let app = signOutSlowly()
        tab("Week", in: app).tap()
        waitForWeek(in: app)
        releaseCall()
        assertAlert("We couldn't sign you out", saying: offline, buttons: ["OK"], in: app)
        add(screenshot(named: "sign-out-failed-on-week"))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        waitForWeek(in: app)
        tab("Family", in: app).tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
    }

    /// Or with the invite up, which it must be said over or instead of.
    @MainActor
    func testSigningOutThatFailsWithASheetUp() {
        let app = signOutSlowly()
        openInvite(in: app)
        releaseCall()
        assertAlert("We couldn't sign you out", saying: offline, buttons: ["OK"], in: app)
        add(screenshot(named: "sign-out-failed-over-a-sheet"))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    /// Has said yes to signing out, which will fail once the test lets it.
    @MainActor
    private func signOutSlowly() -> XCUIApplication {
        let app = launch(["-signedIn", "familystuck", "-holdCalls"], appearance: .light, contentSize: nil)
        openFamily(in: app)
        XCTAssertTrue(app.activityIndicators["Loading"].waitForExistence(timeout: 5))
        releaseCall()
        assertShows(four, in: app)
        chooseInMenu("Sign out", in: app)
        XCTAssertTrue(app.alerts[signOut].waitForExistence(timeout: 5))
        app.alerts.buttons["Sign out"].tap()
        let busy = app.buttons["Signing out"]
        XCTAssertTrue(busy.waitForExistence(timeout: 5))
        XCTAssertFalse(busy.isEnabled)
        add(screenshot(named: "signing-out"))
        return app
    }

    // MARK: Which is you

    @MainActor
    func testChoosingWhichIsYou() {
        chooseSam(name: "choose")
    }

    @MainActor
    func testChoosingWhichIsYouDark() {
        chooseSam(appearance: .dark, name: "choose-dark")
    }

    @MainActor
    func testChoosingWhichIsYouAtTheLargestTextSize() {
        chooseSam(contentSize: largest, name: "choose-ax5")
    }

    @MainActor
    private func chooseSam(
        appearance: XCUIDevice.Appearance = .light, contentSize: String? = nil, name: String
    ) {
        let app = open("family", appearance: appearance, contentSize: contentSize)
        let choose = app.buttons["Choose"]
        XCTAssertTrue(choose.waitForExistence(timeout: 10))
        reveal(choose, in: app)
        choose.tap()
        let sam = app.buttons["Sam"]
        XCTAssertTrue(sam.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Alex"].exists)
        for child in ["Leo", "Mia"] { XCTAssertFalse(app.buttons[child].exists) }
        _ = waitUntilStill(sam)
        add(screenshot(named: name))
        assertOnTheSheet(app.buttons["Alex"], in: app)
        assertOnTheSheet(sam, in: app)
        sam.tap()
        XCTAssertTrue(sam.waitForNonExistence(timeout: 5), "The sheet stayed")
        XCTAssertTrue(app.staticTexts[four[0]].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Which of these is you?"].exists)
        XCTAssertFalse(choose.exists)
    }

    @MainActor
    func testChoosingWhichIsYouThatFails() {
        choosingFails(contentSize: nil, name: "choose-failed")
    }

    @MainActor
    func testChoosingWhichIsYouThatFailsAtTheLargestTextSize() {
        choosingFails(contentSize: largest, name: "choose-failed-ax5")
    }

    /// The sheet stays up and says why, and any of them can be tapped again.
    @MainActor
    private func choosingFails(contentSize: String?, name: String) {
        let app = open("familylinkfails", contentSize: contentSize)
        let choose = app.buttons["Choose"]
        XCTAssertTrue(choose.waitForExistence(timeout: 10))
        reveal(choose, in: app)
        choose.tap()
        let (sam, alex) = (app.buttons["Sam"], app.buttons["Alex"])
        XCTAssertTrue(sam.waitForExistence(timeout: 5))
        _ = waitUntilStill(sam)
        assertOnTheSheet(sam, in: app)
        sam.tap()
        let why = app.staticTexts[offline].firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 5), "It does not say why")
        _ = waitUntilStill(why)
        assertOnTheSheet(why, in: app)
        add(screenshot(named: name))
        for person in [sam, alex] {
            assertOnTheSheet(person, in: app)
            XCTAssertTrue(person.isEnabled, "\(person) can't be tapped again")
        }

        // Closed, the page still asks.
        assertOnTheSheet(sheet(in: app).staticTexts["Which of these is you?"], in: app)
        closeSheet(in: app)
        XCTAssertTrue(choose.exists)
        XCTAssertTrue(app.staticTexts["Which of these is you?"].exists)
        XCTAssertFalse(app.staticTexts[four[0]].exists, "It says that they are Sam")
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
