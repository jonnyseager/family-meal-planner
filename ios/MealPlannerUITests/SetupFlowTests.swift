import XCTest

/// Family setup, keeping a picture of each screen. `-setupDraft` gives it a family to start with.
final class SetupFlowTests: XCTestCase {
    private let title = "Let's set up your family"
    private let largest = "UICTContentSizeCategoryAccessibilityXXXL"

    /// Who each `-setupDraft` has, as VoiceOver hears them.
    private let nine = [
        "Sam, you, teen or adult, no allergies",
        "Alex, teen or adult, no allergies",
        "Leo, age 4 to 6, allergies: nuts",
        "Mia, toddler, allergies: dairy",
        "Ivy, age 7 to 10, no allergies",
        "Noah, age 11 to 14, allergies: gluten, sesame",
        "Grandma, teen or adult, no allergies",
        "Grandad, teen or adult, no allergies",
        "Rose, toddler, no allergies",
    ]

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        turnOnItsSideIfAsked()
    }

    @MainActor
    func testFamilyStep() {
        for (who, count) in [("four", 4), ("five", 5), ("nine", 9)] {
            let app = open(who, appearance: .light)
            let everyone = nine.prefix(count).map { app.buttons[$0] }
            let add = app.buttons["Add a person"]
            let heading = app.staticTexts[title]
            capture("family-\(who)", app: app, top: heading, downTo: app.buttons["That's everyone"])

            for place in everyone + [add] {
                reveal(place, in: app)
                XCTAssertGreaterThanOrEqual(place.frame.width, 44)
                XCTAssertGreaterThanOrEqual(place.frame.height, 44)
            }
            // All read with the screen still, so that they can be compared.
            _ = waitUntilStill(heading)
            let frames = (everyone + [add]).map(\.frame)
            for (index, frame) in frames.enumerated() {
                XCTAssertFalse(frame.intersects(heading.frame), "Number \(index) of \(who) meets the title")
                for (other, next) in frames.enumerated().dropFirst(index + 1) {
                    XCTAssertFalse(frame.intersects(next), "Numbers \(index) and \(other) of \(who) meet")
                }
            }

            let done = app.buttons["That's everyone"]
            reveal(done, in: app)
            XCTAssertTrue(done.isEnabled)
            app.terminate()
        }
    }

    @MainActor
    func testFamilyStepAtTheLargestTextSize() {
        let app = open("five", appearance: .dark, contentSize: largest)
        capture("family-list-dark-ax5", app: app, top: app.staticTexts[title], downTo: app.buttons["That's everyone"])
        assertList(of: Array(nine.prefix(5)), in: app)
    }

    /// "Christopherson" is wider than a place, so everyone goes into the list.
    @MainActor
    func testALongNameMakesAList() {
        let app = open("longname", appearance: .light)
        add(screenshot(named: "family-longname"))
        assertList(of: [nine[0], "Christopherson, teen or adult, no allergies"], in: app)
    }

    /// The app was closed before a new person had a name.
    @MainActor
    func testSomeoneWithNoNameStopsTheStep() {
        let app = open("four", appearance: .light)
        app.buttons["Add a person"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.terminate()

        app.launchArguments = ["-signedIn", "setup", "-keepsAnswers"]
        app.launch()
        XCTAssertTrue(app.buttons["Someone with no name yet, teen or adult, no allergies"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Everyone needs a name."].exists)
        XCTAssertFalse(app.buttons["That's everyone"].isEnabled)
        add(screenshot(named: "family-no-name"))
    }

    /// The steps not built yet are only a title, but the way on and the way back are there.
    @MainActor
    func testGoingOnAndBack() {
        let app = open("four", appearance: .light)
        XCTAssertFalse(app.buttons["Back"].exists)
        app.buttons["That's everyone"].tap()

        XCTAssertTrue(app.staticTexts["Which meals do you usually eat together?"].waitForExistence(timeout: 5))
        let back = app.buttons["Back"]
        XCTAssertGreaterThanOrEqual(waitUntilStill(back).height, 44)
        add(screenshot(named: "second-step"))
        // Near its lower edge, below the pill.
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))

        // Someone's details have neither dots nor Back. "Done" is the way out.
        app.buttons[nine[2]].tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back"].exists)
        done.tap()
        XCTAssertTrue(app.buttons[nine[2]].waitForExistence(timeout: 5))
    }

    @MainActor
    private func open(_ who: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) -> XCUIApplication {
        let app = launch(["-signedIn", "setup", "-setupDraft", who], appearance: appearance, contentSize: contentSize)
        let heading = app.staticTexts[title]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        // With a big family on a small screen the title starts below it, but Sam does not.
        let isInView = app.frame.contains(heading.frame)
        waitForAppearance(appearance, beside: isInView ? heading : app.buttons[nine[0]])
        return app
    }

    /// A row for each person, and both buttons.
    @MainActor
    private func assertList(of people: [String], in app: XCUIApplication) {
        for person in people { reveal(app.buttons[person], in: app) }
        let left = app.staticTexts[title].frame.minX
        for person in people {
            XCTAssertEqual(app.buttons[person].frame.minX, left, accuracy: 1, "\(person) is not a row")
        }
        reveal(app.buttons["Add a person"], in: app)
        reveal(app.buttons["That's everyone"], in: app)
        XCTAssertTrue(app.buttons["That's everyone"].isEnabled)
    }
}
