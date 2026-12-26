import XCTest

/// Family setup, keeping a picture of each screen. `-setupDraft` gives it a family to start with.
final class SetupFlowTests: XCTestCase {
    private let title = "Let's set up your family"
    private let whichMeals = "Which meals do you usually eat together?"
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

    /// "Christopherson" is wider than a place on an iPhone, so everyone goes into the list.
    @MainActor
    func testALongNameMakesAList() throws {
        let app = open("longname", appearance: .light)
        add(screenshot(named: "family-longname"))
        if UIDevice.current.userInterfaceIdiom == .pad { throw XCTSkip("An iPad has room for it in a place") }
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

    /// From the first step to the second, and the way back.
    @MainActor
    func testGoingOnAndBack() {
        let app = open("four", appearance: .light)
        assertReadInOrder(
            bar: ["Back", "Step 1 of 7"], table: nine.prefix(4) + ["Add a person"], words: [title, "That's everyone"],
            in: app
        )
        app.buttons["That's everyone"].tap()

        XCTAssertTrue(app.staticTexts["Which meals do you usually eat together?"].waitForExistence(timeout: 5))
        let back = app.buttons["Back"]
        XCTAssertGreaterThanOrEqual(waitUntilStill(back).height, 44)
        add(screenshot(named: "second-step"))
        assertReadInOrder(
            bar: ["Back", "Step 2 of 7"], table: ["Breakfast", "Lunch", "Dinner"],
            words: ["Which meals do you usually eat together?", "Next"], in: app
        )
        // Someone feeling for "Back" with VoiceOver would find the dots instead.
        let dots = app.descendants(matching: .any)["Step 2 of 7"].firstMatch
        XCTAssertFalse(dots.frame.intersects(back.frame), "The dots, \(dots.frame), are over Back, \(back.frame)")
        // Near its lower edge, below the pill.
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        _ = waitUntilStill(app.staticTexts[title])

        // Someone's details have neither dots nor Back. "Done" is the way out.
        app.buttons[nine[2]].tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back"].exists)
        _ = waitUntilStill(done)
        reveal(done, in: app)
        done.tap()
        XCTAssertTrue(app.buttons[nine[2]].waitForExistence(timeout: 5))
    }

    /// Everyone has a place, or is in a list under the title, or has a place to clear at lunch.
    @MainActor
    func testTheReadingOrderOfABigFamilyAListAndLunch() {
        let add = "Add a person", go = "That's everyone"
        var app = open("nine", appearance: .light)
        assertReadInOrder(bar: ["Back", "Step 1 of 7"], table: nine + [add], words: [title, go], in: app)
        app.terminate()

        app = open("longname", appearance: .light)
        let two = [nine[0], "Christopherson, teen or adult, no allergies"]
        // An iPad has room for Christopherson in a place.
        let isList = UIDevice.current.userInterfaceIdiom != .pad
        assertReadInOrder(
            bar: ["Back", "Step 1 of 7"], table: isList ? [] : two + [add],
            words: [title] + (isList ? two + [add] : []) + [go], in: app
        )
        app.terminate()

        app = open("four", appearance: .light)
        let whoIsOut = "On school and work days, who's out at lunchtime?"
        goOn(from: go, to: "Which meals do you usually eat together?", in: app)
        goOn(to: whoIsOut, in: app)
        assertReadInOrder(
            bar: ["Back", "Step 3 of 7"], table: ["Sam", "Alex", "Leo", "Mia"], words: [whoIsOut, "Next"], in: app
        )
    }

    // MARK: The middle steps

    @MainActor
    func testTheMiddleSteps() {
        answerTheMiddleSteps(in: open("four", appearance: .light), pictures: "middle")
    }

    @MainActor
    func testTheMiddleStepsAtTheLargestTextSize() {
        answerTheMiddleSteps(
            in: open("four", appearance: .dark, contentSize: largest), pictures: "middle-dark-ax5"
        )
    }

    /// The meals are at drawn points, and the sheet starts higher on a small screen or in large text.
    @MainActor
    func testTheMealsAreClearOfTheSheet() {
        for (contentSize, picture) in [(nil, "meals"), ("UICTContentSizeCategoryXXXL", "meals-xxxl")] {
            let app = open("four", appearance: .light, contentSize: contentSize)
            goOn(from: "That's everyone", to: "Which meals do you usually eat together?", in: app)
            let meals = ["Breakfast", "Lunch", "Dinner"].map { app.buttons[$0] }
            let heading = app.staticTexts["Which meals do you usually eat together?"]
            capture(picture, app: app, top: meals[0], downTo: app.buttons["Next"])
            _ = waitUntilStill(heading)
            let frames = meals.map(\.frame)
            XCTAssertLessThanOrEqual(max(frames[0].maxY, frames[1].maxY), frames[2].minY, "A name meets Dinner")
            if app.frame.width < 600 {
                XCTAssertLessThanOrEqual(frames[2].maxY, heading.frame.minY - 24, "The sheet covers Dinner")
            }
            for meal in meals { reveal(meal, in: app) }
            app.terminate()
        }
    }

    /// Nine have places at lunch, but the budget has no room for them. With a name too long for a
    /// place, lunch is chips. Nine is in dark, for pictures at the ordinary text size.
    @MainActor
    func testLunchAndBudgetForABigFamilyAndALongName() {
        let whoIsOut = "On school and work days, who's out at lunchtime?"
        for (who, appearance, names) in [
            ("nine", .dark, ["Sam", "Alex", "Leo", "Mia", "Ivy", "Noah", "Grandma", "Grandad", "Rose"]),
            ("longname", .light, ["Sam", "Christopherson"]),
        ] as [(String, XCUIDevice.Appearance, [String])] {
            let app = open(who, appearance: appearance)
            goOn(from: "That's everyone", to: "Which meals do you usually eat together?", in: app)
            add(screenshot(named: "meals-\(who)"))
            goOn(to: whoIsOut, in: app)
            let everyone = names.map { app.buttons[$0] }
            for person in [everyone[0], everyone[1]] { choose(person, in: app) }
            XCTAssertFalse(app.buttons["Add a person"].exists)
            capture("lunch-\(who)", app: app, top: everyone[0], downTo: app.buttons["Next"])
            _ = waitUntilStill(app.staticTexts[whoIsOut])
            let frames = everyone.map(\.frame)
            for (index, frame) in frames.enumerated() {
                XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), 44)
                for other in frames.dropFirst(index + 1) { XCTAssertFalse(frame.intersects(other), "\(names[index])") }
            }

            goOn(to: "How many snacks a day?", in: app)
            add(screenshot(named: "snacks-\(who)"))
            goOn(to: "Where do you usually do your big shop?", in: app)
            choose(app.buttons["Somewhere else"], in: app)
            goOn(to: "What's your food budget for the week?", in: app)
            add(screenshot(named: "budget-\(who)"))
            app.terminate()
        }
    }

    /// With as many as it is drawn for, whatever is last on a step can be scrolled wholly into view.
    @MainActor
    func testTheEndOfEveryStepCanBeReachedWithNine() {
        let app = open("nine", appearance: .light)
        let scroll = app.scrollViews.firstMatch
        for (index, (heading, last)) in [
            (title, "That's everyone"), ("Which meals do you usually eat together?", "Next"),
            ("On school and work days, who's out at lunchtime?", "Next"), ("How many snacks a day?", "Next"),
            ("Where do you usually do your big shop?", "Next"), ("What's your food budget for the week?", "Next"),
            (check, "Plan my week"),
        ].enumerated() {
            XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5), "\"\(heading)\" did not come")
            _ = waitUntilStill(app.staticTexts[heading])
            if app.buttons["Aldi"].exists { choose(app.buttons["Aldi"], in: app) }
            let button = app.buttons[last]
            bringOnScreen(button, in: app)
            // As far as it goes, by the edge, where there is nothing to tap.
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).press(
                forDuration: 0.05, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.1))
            )
            let frame = waitUntilStill(button)
            XCTAssertTrue(app.frame.contains(frame), "\"\(last)\" is at \(frame) under \"\(heading)\"")
            add(screenshot(named: "nine-end-\(index + 1)"))
            if last != "Plan my week" { button.tap() }
        }
    }

    /// Answers steps two to six, with a picture of each, and then goes back through them all.
    @MainActor
    private func answerTheMiddleSteps(in app: XCUIApplication, pictures: String) {
        func capture(_ step: String, _ heading: String) {
            self.capture("\(pictures)-\(step)", app: app, top: app.staticTexts[heading], downTo: app.buttons["Next"])
        }
        func stepper(_ label: String) -> XCUIElement { app.descendants(matching: .any)[label].firstMatch }

        let meals = "Which meals do you usually eat together?"
        goOn(from: "That's everyone", to: meals, in: app)
        let (breakfast, lunch, dinner) = (app.buttons["Breakfast"], app.buttons["Lunch"], app.buttons["Dinner"])
        XCTAssertTrue(dinner.isSelected)
        XCTAssertFalse(breakfast.isSelected)
        capture("1-meals-first", meals)
        choose(lunch, in: app)
        capture("1-meals", meals)

        let whoIsOut = "On school and work days, who's out at lunchtime?"
        goOn(to: whoIsOut, in: app)
        let (leo, mia) = (app.buttons["Leo"], app.buttons["Mia"])
        XCTAssertFalse(leo.isSelected)
        choose(leo, in: app)
        XCTAssertEqual(leo.value as? String, "Out at lunchtime")
        XCTAssertFalse(mia.isSelected)
        XCTAssertEqual(mia.value as? String ?? "", "")
        capture("2-lunch", whoIsOut)

        let howMany = "How many snacks a day?"
        goOn(to: howMany, in: app)
        XCTAssertFalse(leo.exists, "A place can be tapped on a step that is not about it")
        let (leosSnacks, miasSnacks) = (stepper("Snacks a day for Leo"), stepper("Snacks a day for Mia"))
        for snacks in ["2", "3", "3"] {
            tap(.plus, of: leosSnacks, in: app)
            waitForValue(snacks, in: leosSnacks)
        }
        tap(.minus, of: leosSnacks, in: app)
        waitForValue("2", in: leosSnacks)
        for _ in 0..<2 {
            tap(.minus, of: miasSnacks, in: app)
            waitForValue("0", in: miasSnacks)
        }
        capture("3-snacks", howMany)

        let whichShop = "Where do you usually do your big shop?"
        goOn(to: whichShop, in: app)
        reveal(app.staticTexts[whichShop], in: app)
        XCTAssertFalse(app.buttons["Next"].isEnabled, "It went on with no supermarket")
        let aldi = app.buttons["Aldi"]
        choose(aldi, in: app)
        // Again leaves it chosen.
        choose(aldi, in: app)
        capture("4-shop", whichShop)

        let howMuch = "What's your food budget for the week?"
        goOn(to: howMuch, in: app)
        let budget = stepper("Weekly food budget")
        waitForValue("£60", in: budget)
        let sentence = "Just the food in your meal plan. Families like yours often spend about £60 on that."
        XCTAssertTrue(app.staticTexts[sentence].exists)
        capture("5-budget", howMuch)
        tap(.plus, of: budget, in: app)
        waitForValue("£65", in: budget)
        XCTAssertTrue(app.staticTexts[sentence].exists, "The suggestion went up with the budget")

        goOn(to: "Check everyone's allergies", in: app)
        goBack(to: howMuch, in: app)
        waitForValue("£65", in: budget)
        goBack(to: whichShop, in: app)
        XCTAssertTrue(aldi.isSelected)
        XCTAssertFalse(app.buttons["Tesco"].isSelected)
        goBack(to: howMany, in: app)
        XCTAssertEqual(leosSnacks.value as? String, "2")
        XCTAssertEqual(miasSnacks.value as? String, "0")
        XCTAssertEqual(stepper("Snacks a day for Sam").value as? String, "1")
        goBack(to: whoIsOut, in: app)
        XCTAssertTrue(leo.isSelected)
        XCTAssertFalse(mia.isSelected)
        goBack(to: meals, in: app)
        XCTAssertTrue(lunch.isSelected)
        XCTAssertTrue(dinner.isSelected)
        XCTAssertFalse(breakfast.isSelected)
        goBack(to: title, in: app)
        XCTAssertTrue(app.buttons[nine[2]].exists)
    }

    @MainActor
    private func goBack(to heading: String, in app: XCUIApplication) {
        let back = app.buttons["Back"]
        reveal(back, in: app)
        back.tap()
        XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5), "\"\(heading)\" did not come back")
        _ = waitUntilStill(app.staticTexts[heading])
    }

    private enum Sign { case minus, plus }

    /// To VoiceOver a number and its two buttons are one thing, which it turns up and down. A finger
    /// finds the buttons by where they are: at the end of the line, or in large text under the label.
    @MainActor
    private func tap(_ sign: Sign, of stepper: XCUIElement, in app: XCUIApplication) {
        bringOnScreen(stepper, in: app)
        // Wholly on screen, its line can still be down where the home bar is.
        reveal(stepper, in: app)
        let frame = waitUntilStill(stepper)
        let isLarge = stepper.label == "Weekly food budget"
        // A line of its own is as tall as its buttons, which are 44 to 64. Two lines are taller.
        let isOneLine = frame.height < (isLarge ? 110 : 70)
        let button: CGFloat = isLarge ? (isOneLine ? 56 : 64) : min(frame.height, 64)
        let number: CGFloat = 44 + 2 * 8
        let x: CGFloat = switch (sign, isLarge, isOneLine) {
        case (.minus, false, true): frame.width - button * 1.5 - number
        case (.minus, _, _): button / 2
        case (.plus, false, false): button * 1.5 + number
        case (.plus, _, _): frame.width - button / 2
        }
        stepper.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: x, dy: isOneLine ? frame.height / 2 : frame.height - button / 2))
            .tap()
    }

    // MARK: The allergy check

    /// The whole of setup from nothing, on the screen's own keys, with a picture of every screen.
    @MainActor
    func testSetUpAFamilyLight() {
        let app = launch(["-signedIn", "none"], appearance: .light, contentSize: nil)
        let start = app.buttons["Start a new household"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        waitForAppearance(.light, beside: start)
        add(screenshot(named: "setup-00-start"))
        start.tap()

        let heading = app.staticTexts[title]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        capture("setup-01-yourself", app: app, top: heading, downTo: done(in: app))
        fillIn("Sam", in: app, picture: "setup-02-sam")
        for (name, age, allergies, picture) in [
            ("Alex", nil, [], "setup-03-alex"), ("Leo", "Age 4 to 6", ["Nuts"], "setup-04-leo"),
            ("Mia", "Toddler", ["Dairy", "Egg"], "setup-05-mia"),
        ] as [(String, String?, [String], String)] {
            let another = app.buttons["Add a person"]
            reveal(another, in: app)
            another.tap()
            XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 5))
            _ = waitUntilStill(app.textFields["Name"])
            fillIn(name, age: age, allergies: allergies, in: app, picture: picture)
        }
        for person in [nine[0], nine[1], nine[2], "Mia, toddler, allergies: dairy, egg"] {
            XCTAssertTrue(app.buttons[person].exists, "\(person) is not at the table")
        }
        add(screenshot(named: "setup-06-family"))
        answerTheRest(in: app, pictures: "setup")

        // Every allergy, and nothing can be sent before they have been checked.
        let (plan, checked) = (app.buttons["Plan my week"], app.switches[self.checked])
        let (leo, both) = (app.buttons["Leo, allergies: nuts"], app.buttons["Leo, allergies: nuts, sesame"])
        for person in ["Sam, no allergies", "Alex, no allergies", "Leo, allergies: nuts", "Mia, allergies: dairy, egg"] {
            let row = app.buttons[person]
            reveal(row, in: app)
            XCTAssertGreaterThanOrEqual(row.frame.height, 44)
        }
        XCTAssertFalse(app.buttons[nine[2]].exists, "A place on the table can be tapped")
        XCTAssertEqual(checked.value as? String, "0")
        XCTAssertFalse(plan.isEnabled, "It could be sent unchecked")
        capture("setup-12-check", app: app, top: app.staticTexts[check], downTo: plan)
        tick(in: app)
        XCTAssertTrue(plan.isEnabled)

        reveal(leo, in: app)
        leo.tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 5))
        _ = waitUntilStill(app.textFields["Name"])
        XCTAssertEqual(app.textFields["Name"].value as? String, "Leo")
        choose(app.buttons["Sesame allergy"], in: app)
        capture("setup-13-leo-again", app: app, top: app.textFields["Name"], downTo: app.buttons["Remove Leo"])
        reveal(done(in: app), in: app)
        done(in: app).tap()

        XCTAssertTrue(app.staticTexts[check].waitForExistence(timeout: 5), "Done did not go back to the check")
        _ = waitUntilStill(app.staticTexts[check])
        reveal(both, in: app)
        XCTAssertFalse(leo.exists)
        XCTAssertEqual(checked.value as? String, "0", "It is still ticked after a change")
        XCTAssertFalse(plan.isEnabled)
        capture("setup-14-check-again", app: app, top: app.staticTexts[check], downTo: plan)
        tick(in: app)
        capture("setup-15-checked", app: app, top: app.staticTexts[check], downTo: plan)

        reveal(plan, in: app)
        plan.tap()
        waitForWeek(in: app)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "There was a notice")
        add(screenshot(named: "setup-16-week"))
    }

    @MainActor
    func testAllergyCheckDark() {
        for (who, count) in [("four", 4), ("nine", 9)] {
            let app = open(who, appearance: .dark)
            answerTheRest(in: app)
            capture("check-dark-\(who)", app: app, top: app.staticTexts[check], downTo: app.buttons["Plan my week"])
            assertEveryAllergyIsShown(to: count, in: app)
            tick(in: app)
            add(screenshot(named: "check-dark-\(who)-ticked"))
            app.terminate()
        }
    }

    @MainActor
    func testAllergyCheckAtTheLargestTextSize() {
        let app = open("nine", appearance: .light, contentSize: largest)
        answerTheRest(in: app)
        capture("check-ax5", app: app, top: app.staticTexts[check], downTo: app.buttons["Plan my week"])
        assertEveryAllergyIsShown(to: 9, in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        XCTAssertTrue(plan.isEnabled)
        add(screenshot(named: "check-ax5-ticked"))
    }

    @MainActor
    func testAFailedSaveIsSaidAndTriedAgain() {
        let app = open("four", appearance: .light, scenario: "setupfails")
        answerTheRest(in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        plan.tap()

        let error = app.staticTexts["You're offline. Check your connection and try again."].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        bringOnScreen(error, in: app)
        XCTAssertLessThanOrEqual(error.frame.maxY, plan.frame.minY, "It is not above the button")
        add(screenshot(named: "check-failed"))
        XCTAssertEqual(app.switches[checked].value as? String, "1", "The tick went")
        assertEveryAllergyIsShown(to: 4, in: app)

        reveal(plan, in: app)
        plan.tap()
        waitForWeek(in: app)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "There was a notice")
    }

    @MainActor
    func testAFailedSaveAtTheLargestTextSize() {
        let app = open("four", appearance: .light, contentSize: largest, scenario: "setupfails")
        answerTheRest(in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        plan.tap()

        let error = app.staticTexts["You're offline. Check your connection and try again."].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        _ = waitUntilStill(error)
        add(screenshot(named: "check-failed-ax5-first"))
        bringOnScreen(error, in: app)
        add(screenshot(named: "check-failed-ax5"))
        bringOnScreen(plan, in: app)
        add(screenshot(named: "check-failed-ax5-end"))
        plan.tap()
        waitForWeek(in: app)
    }

    /// The family is on the server, but the app could not read it back. It must not be sent again,
    /// and nothing can be changed: what is on screen is what was saved.
    @MainActor
    func testSavedButNotReadBackOnlyTriesToReadItAgain() {
        let app = open("four", appearance: .light, scenario: "setupunread")
        answerTheRest(in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        plan.tap()

        let error = app.staticTexts["You're offline. Check your connection and try again."].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        bringOnScreen(error, in: app)
        add(screenshot(named: "check-saved-not-read"))
        XCTAssertEqual(familySends(), 1)
        for element in [app.buttons["Back"], app.buttons["Leo, allergies: nuts"], app.switches[checked]] {
            XCTAssertFalse(element.isEnabled, "\(element) responds once it is saved")
            let frame = element.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
        XCTAssertTrue(app.staticTexts[check].exists)
        XCTAssertEqual(app.switches[checked].value as? String, "1")
        XCTAssertTrue(plan.isEnabled)

        reveal(plan, in: app)
        plan.tap()
        waitForWeek(in: app)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "There was a notice")
        XCTAssertEqual(familySends(), 1, "It was sent again")
    }

    /// They do not fit beside a name, so they go under it.
    @MainActor
    func testEveryAllergyOnePersonHasIsWrittenOut() {
        let app = open("four", appearance: .light)
        answerTheRest(in: app)
        let leo = app.buttons["Leo, allergies: nuts"]
        reveal(leo, in: app)
        let usualHeight = leo.frame.height
        leo.tap()
        for allergy in ["Gluten", "Dairy", "Egg", "Fish", "Sesame", "Soy"] {
            choose(app.buttons["\(allergy) allergy"], in: app)
        }
        reveal(done(in: app), in: app)
        done(in: app).tap()
        XCTAssertTrue(app.staticTexts[check].waitForExistence(timeout: 5))
        _ = waitUntilStill(app.staticTexts[check])
        let row = app.buttons["Leo, allergies: gluten, dairy, egg, fish, nuts, sesame, soy"]
        XCTAssertTrue(row.exists)
        bringOnScreen(row, in: app)
        XCTAssertGreaterThan(row.frame.height, usualHeight)
        capture("check-every-allergy", app: app, top: app.staticTexts[check], downTo: app.buttons["Plan my week"])
    }

    /// The words, the switch and all that is round them are one button. Each touch turns it over once.
    @MainActor
    func testTheSwitchTurnsOverFromAnywhereOnItsRow() {
        let app = open("four", appearance: .light)
        answerTheRest(in: app)
        let checked = app.switches[self.checked]
        reveal(checked, in: app)
        let row = waitUntilStill(checked)
        XCTAssertGreaterThanOrEqual(row.height, 44)
        // What is drawn as the switch is at the end, 63 across and 28 tall.
        let middle = row.maxX - 31
        for (place, point) in [
            ("the words", CGPoint(x: row.minX + 40, y: row.midY)),
            ("the gap before the switch", CGPoint(x: row.maxX - 66, y: row.midY)),
            ("the switch", CGPoint(x: middle, y: row.midY)),
            ("above the switch", CGPoint(x: middle, y: row.minY + 3)),
            ("below the switch", CGPoint(x: middle, y: row.maxY - 3)),
        ] {
            XCTContext.runActivity(named: "Touching \(place)") { _ in
                for value in ["1", "0"] {
                    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
                    waitForValue(value, in: checked)
                }
            }
        }
    }

    // MARK: Double taps

    /// "Next" is where "That's everyone" was.
    @MainActor
    func testADoubleTapGoesOnByOneStep() throws {
        try goOnByOneStep(in: open("four", appearance: .light))
    }

    /// Both touches can be waiting when the app gets to them, and then the second comes before the new step.
    @MainActor
    func testADoubleTapGoesOnByOneStepWhenThePhoneIsBusy() throws {
        try goOnByOneStep(in: open("four", appearance: .light), whileBusy: true)
    }

    /// Or the second is handled long after the new step came up, though the finger came down before it. The
    /// same going back.
    @MainActor
    func testADoubleTapGoesOnByOneStepWhenScreensAreSlow() throws {
        let app = open("four", appearance: .light, arguments: ["-slowScreens"])
        try goOnByOneStep(in: app)
        goOn(to: "On school and work days, who's out at lunchtime?", in: app)
        try touchTwice(app.buttons["Back"], at: CGVector(dx: 0.5, dy: 0.5), in: app)
        XCTAssertTrue(app.staticTexts[whichMeals].waitForExistence(timeout: 5), "It went back past the meals")
        _ = waitUntilStill(app.staticTexts[whichMeals])
        XCTAssertTrue(app.staticTexts[whichMeals].exists, "It went back past the meals")
    }

    /// Going back to the first step, the second would ask whether to clear every answer.
    @MainActor
    func testADoubleTapOnBackDoesNotAskAboutGoingBackToTheStart() throws {
        let app = open("four", appearance: .light, arguments: ["-slowScreens"])
        goOn(from: "That's everyone", to: whichMeals, in: app)
        try touchTwice(app.buttons["Back"], at: CGVector(dx: 0.5, dy: 0.5), in: app)
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3), "It asked")
    }

    @MainActor
    private func goOnByOneStep(in app: XCUIApplication, whileBusy: Bool = false) throws {
        let everyone = app.buttons["That's everyone"]
        reveal(everyone, in: app)
        try touchTwice(everyone, at: CGVector(dx: 0.5, dy: 0.5), in: app, whileBusy: whileBusy)
        XCTAssertTrue(app.buttons["Next"].waitForExistence(timeout: 5))
        _ = waitUntilStill(app.buttons["Next"])
        XCTAssertTrue(app.staticTexts[whichMeals].exists, "It went past the meals")
    }

    /// Someone's allergies come up where the check's rows were, so the second touch of a double tap must
    /// not reach them.
    @MainActor
    func testADoubleTapOnTheCheckOnlyOpensSomeone() throws {
        try openOnlySomeone(in: open("four", appearance: .light))
    }

    @MainActor
    func testADoubleTapOnTheCheckOnlyOpensSomeoneWhenScreensAreSlow() throws {
        try openOnlySomeone(in: open("four", appearance: .light, arguments: ["-slowScreens"]))
    }

    @MainActor
    private func openOnlySomeone(in app: XCUIApplication) throws {
        answerTheRest(in: app)
        let leo = app.buttons["Leo, allergies: nuts"]
        // On an iPhone, where "Nuts", "Sesame" and "Soy" come up.
        for across in [0.07, 0.35, 0.5] {
            reveal(leo, in: app)
            try touchTwice(leo, at: CGVector(dx: across, dy: 0.5), in: app)
            XCTAssertTrue(app.buttons["Remove Leo"].waitForExistence(timeout: 5), "Leo was not opened")
            _ = waitUntilStill(done(in: app))
            for allergy in ["Gluten", "Dairy", "Egg", "Fish", "Nuts", "Sesame", "Soy"] {
                XCTAssertEqual(
                    app.buttons["\(allergy) allergy"].isSelected, allergy == "Nuts",
                    "\(allergy) changed, with a double tap \(across) of the way along the row"
                )
            }
            reveal(done(in: app), in: app)
            done(in: app).tap()
            XCTAssertTrue(leo.waitForExistence(timeout: 5))
            _ = waitUntilStill(leo)
        }
    }

    /// Nor may it turn on the switch that says they have checked, or open someone else. On an iPhone the
    /// switch comes up where "Done" was with six people, and with nine a row does.
    @MainActor
    func testADoubleTapOnDoneOnlyGoesBackToTheCheck() throws {
        let five = open("five", appearance: .light)
        five.buttons["Add a person"].tap()
        XCTAssertTrue(five.textFields["Name"].waitForExistence(timeout: 5))
        _ = waitUntilStill(five.textFields["Name"])
        type("Bo", into: five.textFields["Name"], in: five)
        reveal(done(in: five), in: five)
        done(in: five).tap()
        XCTAssertTrue(five.staticTexts[title].waitForExistence(timeout: 5))
        _ = waitUntilStill(five.staticTexts[title])
        try onlyGoBackToTheCheck(in: five)
        five.terminate()
        try onlyGoBackToTheCheck(in: open("nine", appearance: .light))
    }

    @MainActor
    func testADoubleTapOnDoneOnlyGoesBackToTheCheckWhenScreensAreSlow() throws {
        try onlyGoBackToTheCheck(in: open("nine", appearance: .light, arguments: ["-slowScreens"]))
    }

    @MainActor
    private func onlyGoBackToTheCheck(in app: XCUIApplication) throws {
        answerTheRest(in: app)
        let leo = app.buttons["Leo, allergies: nuts"]
        reveal(leo, in: app)
        leo.tap()
        XCTAssertTrue(app.buttons["Remove Leo"].waitForExistence(timeout: 5))
        _ = waitUntilStill(done(in: app))
        reveal(done(in: app), in: app)
        // The upper half, which is where the switch comes up.
        try touchTwice(done(in: app), at: CGVector(dx: 0.8, dy: 0.25), in: app)
        XCTAssertTrue(app.staticTexts[check].waitForExistence(timeout: 5), "Someone else was opened")
        _ = waitUntilStill(app.staticTexts[check])
        XCTAssertTrue(app.staticTexts[check].exists, "Someone else was opened")
        XCTAssertEqual(app.switches[checked].value as? String, "0", "It says they have checked")
        // Touches are felt again.
        tick(in: app)
    }

    /// The tests above would pass if only one of the two touches were ever felt. Both are, once a screen has
    /// been up for a while: where one touch chooses a chip, two leave it as it was.
    @MainActor
    func testBothTouchesOfADoubleTapAreFeltOnceAPersonIsOpen() throws {
        let app = open("four", appearance: .light)
        app.buttons[nine[2]].tap()
        XCTAssertTrue(app.buttons["Remove Leo"].waitForExistence(timeout: 5))
        let (soy, middle) = (app.buttons["Soy allergy"], CGVector(dx: 0.5, dy: 0.5))
        reveal(soy, in: app)
        _ = waitUntilStill(soy)
        XCTAssertFalse(soy.isSelected)
        try touchOnce(soy, at: middle)
        XCTAssertTrue(soy.wait(for: \.isSelected, toEqual: true, timeout: 5), "One touch was not felt")
        _ = waitUntilStill(soy)

        try touchTwice(soy, at: middle, in: app)
        _ = waitUntilStill(soy)
        XCTAssertTrue(soy.isSelected, "Only one of the two was felt")
    }

    /// The finger that taps "Done" is not the only one there may be. One still resting on "Nuts" as Leo is
    /// closed must not take his allergy away as it lifts.
    @MainActor
    func testAFingerLeftOnAnAllergyDoesNotChangeItOnceTheyAreClosed() throws {
        let app = open("four", appearance: .light)
        answerTheRest(in: app)
        let leo = app.buttons["Leo, allergies: nuts"]
        reveal(leo, in: app)
        leo.tap()
        let nuts = app.buttons["Nuts allergy"]
        XCTAssertTrue(nuts.waitForExistence(timeout: 5))
        _ = waitUntilStill(done(in: app))
        reveal(done(in: app), in: app)
        XCTAssertTrue(nuts.isHittable, "Both have to be on screen")
        try rest(on: nuts, whileTapping: done(in: app), thenLiftAfter: 0.1)
        XCTAssertTrue(app.staticTexts[check].waitForExistence(timeout: 5), "Done was not felt")
        _ = waitUntilStill(app.staticTexts[check])
        XCTAssertTrue(leo.exists, "Leo's nut allergy went")
    }

    // MARK: Back to the start

    private let backToStart = "Go back to the start?"
    private let isCleared = "The answers you've given so far will be cleared."
    private let offline = "You're offline. Check your connection and try again."

    @MainActor
    private func askToGoBack(in app: XCUIApplication, line: UInt = #line) {
        let back = app.buttons["Back"]
        reveal(back, in: app)
        back.tap()
        assertAlert(backToStart, saying: isCleared, buttons: ["Clear and go back", "Keep going"], in: app, line: line)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard is under the question", line: line)
    }

    /// Nothing is said once they are there. Anything that was would come after a moment.
    @MainActor
    private func assertAtTheStart(_ app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts["Set up your household"].waitForExistence(timeout: 10), line: line)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "Something was said", line: line)
    }

    /// Someone who meant to join a household, and has started typing.
    @MainActor
    func testBackToTheStartFromTheFirstScreen() {
        backFromTheFirstScreen("light", appearance: .light)
    }

    @MainActor
    func testBackToTheStartFromTheFirstScreenDark() {
        backFromTheFirstScreen("dark", appearance: .dark)
    }

    @MainActor
    func testBackToTheStartFromTheFirstScreenAtTheLargestTextSize() {
        backFromTheFirstScreen("dark-ax5", appearance: .dark, contentSize: largest)
    }

    @MainActor
    private func backFromTheFirstScreen(
        _ picture: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil
    ) {
        let app = launch(["-signedIn", "none"], appearance: appearance, contentSize: contentSize)
        let start = app.buttons["Start a new household"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        waitForAppearance(appearance, beside: app.staticTexts["Set up your household"])
        reveal(start, in: app)
        start.tap()

        let (heading, back, name) = (app.staticTexts[title], app.buttons["Back"], app.textFields["Name"])
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        _ = waitUntilStill(heading)
        XCTAssertGreaterThanOrEqual(back.frame.height, 44)
        XCTAssertGreaterThanOrEqual(back.frame.width, 44)
        assertReadInOrder(bar: ["Back"], table: [], words: [title, "Done"], in: app)
        XCTAssertFalse(app.descendants(matching: .any)["Step 1 of 7"].exists, "There are dots on someone's details")
        capture("back-first-\(picture)", app: app, top: back, downTo: done(in: app))

        // Straight from the keyboard, where there is room for "Back" above it.
        reveal(name, in: app)
        name.tap()
        waitForKeyboard(in: app)
        name.typeText("Sam")
        waitForValue("Sam", in: name)
        bringOnScreen(back, middleBelow: 62, in: app)
        back.tap()
        assertAlert(backToStart, saying: isCleared, buttons: ["Clear and go back", "Keep going"], in: app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard is under the question")
        _ = waitUntilStill(app.alerts.firstMatch)
        add(screenshot(named: "back-first-asked-\(picture)"))
        answer("Keep going", in: app)
        XCTAssertEqual(name.value as? String, "Sam")
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "The keyboard came back")

        askToGoBack(in: app)
        answer("Clear and go back", in: app)
        assertAtTheStart(app)
        reveal(start, in: app)
        start.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 10), "They are at a table that was cleared")
        _ = waitUntilStill(heading)
        XCTAssertNotEqual(name.value as? String, "Sam")
        XCTAssertFalse(done(in: app).isEnabled)
        XCTAssertTrue(back.exists)
    }

    /// With a family begun. Someone's details opened later have only "Done".
    @MainActor
    func testBackToTheStartFromTheFamilyStep() {
        backFromTheFamilyStep("light", appearance: .light)
    }

    @MainActor
    func testBackToTheStartFromTheFamilyStepDark() {
        backFromTheFamilyStep("dark", appearance: .dark)
    }

    @MainActor
    func testBackToTheStartFromTheFamilyStepAtTheLargestTextSize() {
        backFromTheFamilyStep("dark-ax5", appearance: .dark, contentSize: largest)
    }

    @MainActor
    private func backFromTheFamilyStep(
        _ picture: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil
    ) {
        let app = open("four", appearance: appearance, contentSize: contentSize)
        let back = app.buttons["Back"]
        XCTAssertGreaterThanOrEqual(waitUntilStill(back).height, 44)
        let dots = app.descendants(matching: .any)["Step 1 of 7"].firstMatch
        XCTAssertFalse(dots.frame.intersects(back.frame), "The dots, \(dots.frame), are over Back, \(back.frame)")
        askToGoBack(in: app)
        _ = waitUntilStill(app.alerts.firstMatch)
        add(screenshot(named: "back-family-asked-\(picture)"))
        answer("Keep going", in: app)
        for person in nine.prefix(4) { XCTAssertTrue(app.buttons[person].exists, "\(person) went") }

        let leo = app.buttons[nine[2]]
        reveal(leo, in: app)
        leo.tap()
        XCTAssertTrue(app.buttons["Remove Leo"].waitForExistence(timeout: 5))
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "There are two ways out of someone's details")
        reveal(done(in: app), in: app)
        done(in: app).tap()

        XCTAssertTrue(back.waitForExistence(timeout: 5))
        _ = waitUntilStill(app.staticTexts[title])
        // The question goes with the app when it is put away, and nothing is left waiting for an answer.
        askToGoBack(in: app)
        XCUIDevice.shared.press(.home)
        let isAway = expectation(for: NSPredicate { _, _ in app.state != .runningForeground }, evaluatedWith: nil)
        wait(for: [isAway], timeout: 10)
        app.activate()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5), "It still asks")
        XCTAssertTrue(back.isEnabled && app.buttons["That's everyone"].isEnabled)

        askToGoBack(in: app)
        answer("Clear and go back", in: app)
        assertAtTheStart(app)
        let start = app.buttons["Start a new household"]
        reveal(start, in: app)
        start.tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10), "They are at a table that was cleared")
        type("Kim", into: app.textFields["Name"], in: app)
        reveal(done(in: app), in: app)
        done(in: app).tap()
        XCTAssertTrue(app.buttons["Kim, you, teen or adult, no allergies"].waitForExistence(timeout: 5))
        for person in nine.prefix(4) { XCTAssertFalse(app.buttons[person].exists, "\(person) is still there") }
    }

    /// No answer goes, on the screen or on the phone, and everything there works again.
    @MainActor
    func testNotGoingBackKeepsEveryAnswer() {
        var app = launch(["-signedIn", "setupstuck"], appearance: .light, contentSize: nil)
        let (name, nuts) = (app.textFields["Name"], app.buttons["Nuts allergy"])
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        waitForAppearance(.light, beside: app.staticTexts[title])
        type("Sam", into: name, in: app)
        choose(nuts, in: app)
        askToGoBack(in: app)
        app.alerts.buttons["Clear and go back"].tap()
        assertAlert("We couldn't go back", saying: offline, buttons: ["OK"], in: app)
        _ = waitUntilStill(app.alerts["We couldn't go back"])
        add(screenshot(named: "back-failed"))
        answer("OK", in: app)
        XCTAssertEqual(name.value as? String, "Sam")
        XCTAssertTrue(nuts.isSelected)
        app.terminate()

        app = XCUIApplication()
        app.launchArguments = ["-signedIn", "setupstuck", "-keepsAnswers"]
        app.launch()
        let sam = "Sam, you, teen or adult, allergies: nuts"
        XCTAssertTrue(app.buttons[sam].waitForExistence(timeout: 10), "Sam's nut allergy is not on the phone")
        _ = waitUntilStill(app.staticTexts[title])
        askToGoBack(in: app)
        app.alerts.buttons["Clear and go back"].tap()
        assertAlert("We couldn't go back", saying: offline, buttons: ["OK"], in: app)
        answer("OK", in: app)
        app.buttons[sam].tap()
        XCTAssertTrue(app.buttons["Dairy allergy"].waitForExistence(timeout: 5))
        choose(app.buttons["Dairy allergy"], in: app)
        reveal(done(in: app), in: app)
        done(in: app).tap()
        XCTAssertTrue(app.buttons["Sam, you, teen or adult, allergies: dairy, nuts"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testNothingElseRespondsOnTheWayBackToTheStart() {
        var app = launch(
            ["-signedIn", "setup", "-setupDraft", "four", "-holdCalls"], appearance: .light, contentSize: nil
        )
        XCTAssertTrue(app.buttons["That's everyone"].waitForExistence(timeout: 10))
        _ = waitUntilStill(app.staticTexts[title])
        wait(on: ["Add a person", "That's everyone"] + nine.prefix(4), picture: "back-family-waiting", in: app)
        releaseCall()
        assertAtTheStart(app)
        app.terminate()

        // And with a name being typed, which fails.
        app = launch(["-signedIn", "setupstuck", "-holdCalls"], appearance: .light, contentSize: nil)
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        type("Sam", into: name, in: app)
        wait(on: ["Nuts allergy", "This is me"], picture: "back-first-waiting", in: app)
        XCTAssertFalse(name.isEnabled || done(in: app).isEnabled)
        name.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "The name can be changed")
        releaseCall()
        assertAlert("We couldn't go back", saying: offline, buttons: ["OK"], in: app)
        answer("OK", in: app)
        XCTAssertEqual(name.value as? String, "Sam")
        XCTAssertFalse(app.buttons["Nuts allergy"].isSelected, "It changed while they were going back")
        XCTAssertTrue(app.buttons["Back"].isEnabled && done(in: app).isEnabled)
        choose(app.buttons["Nuts allergy"], in: app)
    }

    /// Says yes to going back, and taps everything else while that is on its way.
    @MainActor
    private func wait(on others: [String], picture: String, in app: XCUIApplication) {
        askToGoBack(in: app)
        answer("Clear and go back", in: app)
        let going = app.buttons["Going back"]
        XCTAssertTrue(going.waitForExistence(timeout: 5), "It does not show that it is going back")
        XCTAssertFalse(app.buttons["Back"].exists)
        add(screenshot(named: picture))
        for other in [going] + others.map({ app.buttons[$0] }) {
            XCTAssertFalse(other.isEnabled, "\(other) responds on the way back")
            let frame = other.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
        XCTAssertTrue(going.exists)
        XCTAssertTrue(app.staticTexts[title].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    /// Another adult has finished it meanwhile. Leaving now could delete their family.
    @MainActor
    func testAFamilySetUpOnAnotherDeviceIsNotLeft() {
        let app = open("four", appearance: .light, scenario: "setupelsewhere")
        askToGoBack(in: app)
        app.alerts.buttons["Clear and go back"].tap()
        let notice = app.alerts["Your family was already set up"]
        // The tabs come up with it, and on a busy Mac that can take 20 seconds the first time.
        XCTAssertTrue(notice.waitForExistence(timeout: 40), "It was not said")
        answer("OK", in: app)
        let sam = app.staticTexts["Sam, teen or adult, no allergies"]
        XCTAssertTrue(sam.waitForExistence(timeout: 10), "They are not at their family")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "Something else was said")
    }

    /// An invite link opened with the question up.
    @MainActor
    func testAnInviteLinkWhileItAsksAboutGoingBack() {
        let app = open("four", appearance: .light)
        askToGoBack(in: app)
        XCUIDevice.shared.system.open(URL(string: "mealplanner://join/K7M2PQ")!)
        let already = app.alerts["You're already in a household."]
        XCTAssertTrue(already.waitForExistence(timeout: 10), "The link was lost")
        _ = waitUntilStill(already)
        already.buttons["OK"].tap()
        XCTAssertTrue(already.waitForNonExistence(timeout: 5))
        // If the link put the app away first, the question went then.
        if app.alerts[backToStart].waitForExistence(timeout: 3) { answer("Keep going", in: app) }
        XCTAssertTrue(app.buttons["That's everyone"].isEnabled)
        for person in nine.prefix(4) { XCTAssertTrue(app.buttons[person].isEnabled, "\(person) is locked") }
        askToGoBack(in: app)
        answer("Clear and go back", in: app)
        assertAtTheStart(app)
    }

    /// Or once they have said yes. A household to join may be what they are going back for.
    @MainActor
    func testAnInviteLinkOnTheWayBackToTheStart() {
        let app = open("four", appearance: .light, arguments: ["-holdCalls"])
        askToGoBack(in: app)
        answer("Clear and go back", in: app)
        let going = app.buttons["Going back"]
        XCTAssertTrue(going.waitForExistence(timeout: 5))
        XCUIDevice.shared.system.open(URL(string: "mealplanner://join/K7M2PQ")!)
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3), "It did not wait")
        XCTAssertTrue(going.exists)

        releaseCall()
        let code = app.textFields["Invite code"]
        XCTAssertTrue(code.waitForExistence(timeout: 10), "The link was lost")
        XCTAssertEqual(code.value as? String, "K7M2PQ")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Something was said")
    }

    // MARK: A pointer

    /// A trackpad or a mouse, which only an iPad has. A click is a touch to the guard above, and a scroll
    /// is not.
    @MainActor
    func testAPointerScrollsAndClicksOnceAStepHasChanged() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("An iPhone has no pointer") }
        // Steps that are taller than the screen.
        let big = open("nine", appearance: .light, contentSize: largest)
        reveal(big.buttons["That's everyone"], in: big)
        big.buttons["That's everyone"].click()
        XCTAssertTrue(big.staticTexts[whichMeals].waitForExistence(timeout: 5), "The click was not felt")
        let next = big.buttons["Next"]
        let before = waitUntilStill(next).minY
        big.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: 300)
        XCTAssertLessThan(waitUntilStill(next).minY, before - 40, "It did not scroll")
        reveal(next, in: big)
        next.click()
        let leo = big.buttons["Leo"]
        XCTAssertTrue(leo.waitForExistence(timeout: 5), "The click was not felt")
        _ = waitUntilStill(leo)
        reveal(leo, in: big)
        leo.click()
        XCTAssertTrue(leo.isSelected, "The click did not choose him")
        big.terminate()

        // Where one of Alex's allergies comes up over a row of the check.
        let app = open("four", appearance: .light)
        answerTheRest(in: app)
        let alex = app.buttons["Alex, no allergies"]
        reveal(alex, in: app)
        let row = waitUntilStill(alex)
        alex.click()
        XCTAssertTrue(app.buttons["Remove Alex"].waitForExistence(timeout: 5), "The click was not felt")
        _ = waitUntilStill(done(in: app))
        let allergies = ["Gluten", "Dairy", "Egg", "Fish", "Nuts", "Sesame", "Soy"].map { app.buttons["\($0) allergy"] }
        let under = try XCTUnwrap(
            allergies.map { $0.frame.intersection(row) }.first { $0.height > 10 && $0.width > 10 },
            "No allergy comes up there"
        )
        done(in: app).click()
        XCTAssertTrue(alex.waitForExistence(timeout: 5), "The click was not felt")
        XCTAssertEqual(waitUntilStill(alex), row)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: under.midX, dy: under.midY)).doubleClick()
        XCTAssertTrue(app.buttons["Remove Alex"].waitForExistence(timeout: 5), "Alex was not opened")
        _ = waitUntilStill(done(in: app))
        for allergy in allergies { XCTAssertFalse(allergy.isSelected, "\(allergy) was chosen") }
    }

    /// The offline service counts the sends, with any still held. The first one fails, so that the
    /// next try shows a second would have been counted.
    @MainActor
    func testItIsSentOnceAndNothingElseRespondsMeanwhile() {
        let app = launch(
            ["-signedIn", "setupfails", "-setupDraft", "four", "-holdCalls"], appearance: .light, contentSize: nil
        )
        XCTAssertTrue(app.buttons["That's everyone"].waitForExistence(timeout: 10))
        answerTheRest(in: app)
        tick(in: app)
        let plan = app.buttons["Plan my week"]
        reveal(plan, in: app)
        let button = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: plan.frame.midX, dy: plan.frame.midY))
        // Not `doubleTap()`, which reaches the button only once.
        button.tap()
        button.tap()

        let saving = app.buttons["Saving"]
        XCTAssertTrue(saving.waitForExistence(timeout: 10))
        XCTAssertEqual(familySends(), 1, "The second tap sent it again")
        XCTAssertFalse(plan.exists)
        add(screenshot(named: "check-saving"))
        let others = [saving, app.buttons["Back"], app.buttons["Leo, allergies: nuts"], app.switches[checked]]
        for element in others {
            XCTAssertFalse(element.isEnabled, "\(element) responds while it saves")
            let frame = element.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
        XCTAssertTrue(saving.exists)
        XCTAssertTrue(app.staticTexts[check].exists)
        XCTAssertEqual(app.switches[checked].value as? String, "1")

        releaseCall()
        XCTAssertTrue(plan.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You're offline. Check your connection and try again."].firstMatch.exists)
        XCTAssertEqual(familySends(), 1, "It was sent again while it was saving")

        reveal(plan, in: app)
        plan.tap()
        XCTAssertTrue(saving.waitForExistence(timeout: 10))
        releaseCall()
        waitForWeek(in: app)
        XCTAssertEqual(familySends(), 2)
    }

    /// Someone's details, typed on the keys, and Done.
    @MainActor
    private func fillIn(
        _ name: String, age: String? = nil, allergies: [String] = [], in app: XCUIApplication, picture: String
    ) {
        let field = app.textFields["Name"]
        reveal(field, in: app)
        field.tap()
        waitForKeyboard(in: app)
        tapKeys(name, in: app)
        waitForValue(name, in: field)
        putKeyboardAway(in: app)
        if let age { choose(app.buttons[age], in: app) }
        for allergy in allergies { choose(app.buttons["\(allergy) allergy"], in: app) }
        scrollToTop(app, top: field)
        add(screenshot(named: picture))
        reveal(done(in: app), in: app)
        done(in: app).tap()
        XCTAssertTrue(app.buttons["Add a person"].waitForExistence(timeout: 5))
        _ = waitUntilStill(app.staticTexts[title])
    }

    /// The first of the family that `-setupDraft` has, each wholly on screen once scrolled to.
    @MainActor
    private func assertEveryAllergyIsShown(to count: Int, in app: XCUIApplication) {
        for person in [
            "Sam, no allergies", "Alex, no allergies", "Leo, allergies: nuts", "Mia, allergies: dairy",
            "Ivy, no allergies", "Noah, allergies: gluten, sesame", "Grandma, no allergies",
            "Grandad, no allergies", "Rose, no allergies",
        ].prefix(count) {
            let row = app.buttons[person]
            XCTAssertTrue(row.exists, "\(person) is not in the check")
            bringOnScreen(row, in: app)
        }
    }

    // MARK: Someone's details

    @MainActor
    func testStartingWithYourself() {
        let app = start()
        XCTAssertTrue(
            app.staticTexts["About two minutes. Start with yourself. You can change anything later."].exists
        )
        let (name, done) = (app.textFields["Name"], done(in: app))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard opened by itself")
        XCTAssertFalse(done.isEnabled)
        XCTAssertFalse(app.buttons["Remove this person"].exists)
        XCTAssertTrue(app.buttons["This is me"].isSelected)
        capture("person-starting", app: app, top: app.staticTexts[title], downTo: done)

        reveal(name, in: app)
        name.tap()
        waitForKeyboard(in: app)
        name.typeText("   ")
        waitForValue("   ", in: name)
        XCTAssertFalse(done.isEnabled, "Spaces are not a name")
        name.typeText("Sam")
        waitForValue("   Sam", in: name)
        XCTAssertTrue(done.isEnabled)
        putKeyboardAway(in: app)
        XCTAssertTrue(name.exists, "The keyboard's own Done closed the details")

        reveal(done, in: app)
        done.tap()
        XCTAssertTrue(app.buttons[nine[0]].waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        add(screenshot(named: "family-only-sam"))
    }

    @MainActor
    func testAddingAPerson() {
        let app = start()
        type("Sam", into: app.textFields["Name"], in: app)
        reveal(done(in: app), in: app)
        done(in: app).tap()

        let add = app.buttons["Add a person"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        _ = waitUntilStill(add)
        add.tap()
        let (name, wontEat) = (app.textFields["Name"], app.textFields["Won't eat"])
        let (me, age) = (app.buttons["This is me"], app.buttons["Age 4 to 6"])
        let (nuts, dairy) = (app.buttons["Nuts allergy"], app.buttons["Dairy allergy"])
        let vegetarian = app.buttons["Vegetarian"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard opened by itself")
        for chip in [me, age, nuts, dairy, vegetarian] {
            XCTAssertFalse(chip.isSelected, "\(chip) was already chosen")
            XCTAssertGreaterThanOrEqual(chip.frame.height, 44)
        }

        type("Leo", into: name, in: app)
        choose(age, in: app)
        XCTAssertTrue(me.waitForNonExistence(timeout: 5), "A child cannot be me")
        choose(nuts, in: app)
        XCTAssertEqual(nuts.value as? String ?? "", "")
        choose(vegetarian, in: app)
        type("mushrooms", into: wontEat, in: app)
        let remove = app.buttons["Remove Leo"]
        capture("person-leo", app: app, top: name, downTo: remove)
        reveal(done(in: app), in: app)
        done(in: app).tap()

        let leo = app.buttons[nine[2]]
        XCTAssertTrue(leo.waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        self.add(screenshot(named: "family-sam-and-leo"))
        leo.tap()

        // As it was left.
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Leo")
        XCTAssertEqual(wontEat.value as? String, "mushrooms")
        XCTAssertFalse(me.exists)
        for chip in [age, nuts, vegetarian] { XCTAssertTrue(chip.isSelected, "\(chip) was lost") }
        XCTAssertFalse(dairy.isSelected)
        XCTAssertFalse(app.buttons["Teen or adult"].isSelected)
        // Choosing the same age again leaves it.
        choose(age, in: app)

        ask(toRemove: "Leo", in: app, picture: "person-remove")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Leo")

        ask(toRemove: "Leo", in: app)
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons[nine[0]].waitForExistence(timeout: 5))
        XCTAssertFalse(leo.exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    @MainActor
    func testRemovingSomeoneWithNoNameButAnAllergyAsks() {
        let app = open("four", appearance: .light)
        let add = app.buttons["Add a person"]
        let remove = app.buttons["Remove this person"]
        // With nothing to lose they just go.
        add.tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        _ = waitUntilStill(remove)
        reveal(remove, in: app)
        remove.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        _ = waitUntilStill(add)
        XCTAssertFalse(app.buttons["Someone with no name yet, teen or adult, no allergies"].exists)

        add.tap()
        let nuts = app.buttons["Nuts allergy"]
        XCTAssertTrue(nuts.waitForExistence(timeout: 5))
        _ = waitUntilStill(nuts)
        choose(nuts, in: app)
        ask(toRemove: "this person", in: app, picture: "person-remove-no-name")
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Someone with no name yet, teen or adult, allergies: nuts"].exists)
        for person in nine.prefix(4) { XCTAssertTrue(app.buttons[person].exists, "\(person) went too") }
    }

    @MainActor
    func testPersonDetailsAtTheLargestTextSize() {
        let app = open("four", appearance: .dark, contentSize: largest)
        let leo = app.buttons[nine[2]]
        reveal(leo, in: app)
        leo.tap()
        let (name, remove) = (app.textFields["Name"], app.buttons["Remove Leo"])
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        capture("person-dark-ax5", app: app, top: name, downTo: remove)

        scrollToTop(app, top: name)
        reveal(name, in: app)
        name.tap()
        assertAboveKeyboard(name, in: app)
        name.typeText("nie")
        waitForValue("Leonie", in: name)
        assertAboveKeyboard(name, in: app)
        add(screenshot(named: "person-dark-ax5-keyboard"))
        bringOnScreen(done(in: app), in: app)
        bringOnScreen(app.buttons["Remove Leonie"], in: app)
        add(screenshot(named: "person-dark-ax5-keyboard-end"))
    }

    @MainActor
    func testPersonDetailsDark() {
        let app = open("four", appearance: .dark)
        app.buttons[nine[2]].tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 5))
        capture("person-dark", app: app, top: app.textFields["Name"], downTo: app.buttons["Remove Leo"])
    }

    /// Part way through a name, and with everything checked.
    @MainActor
    func testTurningAnIPadKeepsWhereYouAre() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("An iPhone stays upright") }
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let ways: [UIDeviceOrientation] = restingOrientation == .portrait
            ? [.landscapeLeft, .portrait] : [.portrait, .landscapeLeft]
        func turn(_ way: UIDeviceOrientation, _ picture: String) {
            XCUIDevice.shared.orientation = way
            let isTurned = expectation(
                for: NSPredicate { _, _ in (app.frame.width > app.frame.height) == way.isLandscape },
                evaluatedWith: nil
            )
            wait(for: [isTurned], timeout: 10)
            Thread.sleep(forTimeInterval: 2)
            add(screenshot(named: "\(picture)-\(way.isLandscape ? "side" : "upright")"))
        }

        let app = open("four", appearance: .light)
        app.buttons[nine[2]].tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        _ = waitUntilStill(name)
        name.tap()
        waitForKeyboard(in: app)
        name.typeText("nie")
        waitForValue("Leonie", in: name)
        for way in ways {
            turn(way, "turned-name")
            XCTAssertEqual(name.value as? String, "Leonie", "What was typed went")
            XCTAssertTrue(app.buttons["Nuts allergy"].isSelected)
            XCTAssertTrue(app.buttons["Remove Leonie"].exists, "They are not Leonie's details")
        }
        // Still typing in it.
        name.typeText("a")
        waitForValue("Leoniea", in: name)
        name.typeText(XCUIKeyboardKey.delete.rawValue)
        waitForValue("Leonie", in: name)
        putKeyboardAway(in: app)
        reveal(done(in: app), in: app)
        done(in: app).tap()
        XCTAssertTrue(app.buttons["Leonie, age 4 to 6, allergies: nuts"].waitForExistence(timeout: 5))

        goOn(from: "That's everyone", to: "Which meals do you usually eat together?", in: app)
        choose(app.buttons["Lunch"], in: app)
        turn(ways[0], "turned-meals")
        XCTAssertTrue(app.buttons["Lunch"].isSelected && app.buttons["Dinner"].isSelected)
        turn(ways[1], "turned-meals")
        goOn(to: "On school and work days, who's out at lunchtime?", in: app)
        goOn(to: "How many snacks a day?", in: app)
        goOn(to: "Where do you usually do your big shop?", in: app)
        choose(app.buttons["Aldi"], in: app)
        goOn(to: "What's your food budget for the week?", in: app)
        goOn(to: check, in: app)
        tick(in: app)
        for way in ways {
            turn(way, "turned-check")
            XCTAssertTrue(app.staticTexts[check].exists, "It went to another step")
            XCTAssertEqual(app.switches[checked].value as? String, "1", "The tick went")
            XCTAssertTrue(app.buttons["Leonie, allergies: nuts"].exists)
            XCTAssertTrue(app.buttons["Plan my week"].isEnabled)
        }
    }

    /// A card leaves everyone round the table while someone's name is typed. Whether it is too long
    /// for a place there is settled by Done, not by a key.
    @MainActor
    func testANameTooLongForAPlaceWaitsForDone() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad, restingOrientation == .portrait else {
            throw XCTSkip("For an iPad, upright")
        }
        let app = open("four", appearance: .light)
        let sam = waitUntilStill(app.buttons[nine[0]])
        // Down through the colour of Sam's plate, clear of his initial, the clock and any dish. His
        // place moves a little for a taller card or a longer name, but the line still crosses it.
        // Above a list there is only cloth.
        let line = CGPoint(x: sam.midX - 40, y: 40)
        func samHasAPlate() -> Bool {
            _ = waitUntilStill(app.textFields["Name"].exists ? app.textFields["Name"] : app.buttons[nine[0]])
            return Self.brightness(downFrom: line, points: Int(app.frame.height - line.y)).count { $0 < 0.25 } > 60
        }
        XCTAssertTrue(samHasAPlate())

        app.buttons[nine[1]].tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let resting = waitUntilStill(name)
        XCTAssertTrue(samHasAPlate(), "The table changed as the details opened")

        name.tap()
        waitForKeyboard(in: app)
        XCTAssertEqual(waitUntilStill(name).width, resting.width, accuracy: 1, "The keyboard changed the card")
        XCTAssertTrue(samHasAPlate(), "The table changed as the keyboard came")
        name.typeText("anderbartholomewson")
        waitForValue("Alexanderbartholomewson", in: name)
        XCTAssertTrue(samHasAPlate(), "The table changed as the name was typed")
        add(screenshot(named: "person-longname-typed"))

        putKeyboardAway(in: app)
        XCTAssertTrue(samHasAPlate(), "The table changed as the keyboard went")
        reveal(done(in: app), in: app)
        done(in: app).tap()
        let alex = "Alexanderbartholomewson, teen or adult, no allergies"
        XCTAssertTrue(app.buttons[alex].waitForExistence(timeout: 5))
        assertList(of: [nine[0], alex, nine[2], nine[3]], in: app)
        XCTAssertFalse(samHasAPlate(), "Everyone still has a place")
        add(screenshot(named: "person-longname-list"))
    }

    // MARK: Helpers

    /// What VoiceOver comes to, in its order. It does not go into a button.
    @MainActor
    private func readingOrder(in app: XCUIApplication) -> [String] {
        func labels(_ element: any XCUIElementSnapshot) -> [String] {
            let inside = element.elementType == .button ? [] : element.children.flatMap(labels)
            return (element.label.isEmpty ? [] : [element.label]) + inside
        }
        return (try? app.scrollViews.firstMatch.snapshot().children.flatMap(labels)) ?? []
    }

    /// VoiceOver comes to these in this order, whatever it comes to in between: the whole table before
    /// the words, even where they are beside each other. "Back" and the dots are first of all on an
    /// iPhone, where they are on the cloth, and on an iPad they are first on the card.
    @MainActor
    private func assertReadInOrder(
        bar: [String], table: [String], words: [String], in app: XCUIApplication, line: UInt = #line
    ) {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let labels = isPad ? table + bar + words : bar + table + words
        XCTAssertEqual(readingOrder(in: app).filter(labels.contains), labels, "Read in another order", line: line)
    }

    /// With no answers yet, so on your own details.
    @MainActor
    private func start() -> XCUIApplication {
        let app = launch(["-signedIn", "setup"], appearance: .light, contentSize: nil)
        let heading = app.staticTexts[title]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        waitForAppearance(.light, beside: heading)
        return app
    }

    /// The screen's own, not the keyboard's.
    @MainActor
    private func done(in app: XCUIApplication) -> XCUIElement {
        app.scrollViews.firstMatch.buttons["Done"]
    }

    @MainActor
    private func type(_ text: String, into field: XCUIElement, in app: XCUIApplication) {
        reveal(field, in: app)
        field.tap()
        waitForKeyboard(in: app)
        field.typeText(text)
        waitForValue(text, in: field)
        putKeyboardAway(in: app)
    }

    /// With its return key, which says "Done".
    @MainActor
    private func putKeyboardAway(in app: XCUIApplication) {
        waitForKeyboard(in: app)
        app.keyboards.buttons["Done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard stayed")
    }

    @MainActor
    private func ask(toRemove name: String, in app: XCUIApplication, picture: String? = nil) {
        let remove = app.buttons["Remove \(name)"]
        reveal(remove, in: app)
        remove.tap()
        let alert = app.alerts["Remove \(name)?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "It did not ask")
        XCTAssertTrue(alert.buttons["Cancel"].exists)
        guard let picture else { return }
        _ = waitUntilStill(alert)
        add(screenshot(named: picture))
    }

    @MainActor
    private func open(
        _ who: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil, scenario: String = "setup",
        arguments: [String] = []
    ) -> XCUIApplication {
        let app = launch(
            ["-signedIn", scenario, "-setupDraft", who] + arguments, appearance: appearance, contentSize: contentSize
        )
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
