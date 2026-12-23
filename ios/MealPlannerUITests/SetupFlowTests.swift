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

    /// From the first step to the second, and the way back.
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
    private func goOn(from button: String = "Next", to heading: String, in app: XCUIApplication) {
        let next = app.buttons[button]
        reveal(next, in: app)
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5), "\"\(heading)\" did not come")
        _ = waitUntilStill(app.staticTexts[heading])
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
        let frame = waitUntilStill(stepper)
        let isLarge = stepper.label == "Weekly food budget"
        let isOneLine = frame.height < (isLarge ? 110 : 60)
        let button: CGFloat = isOneLine ? (isLarge ? 56 : 44) : 64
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
        reveal(remove, in: app)
        remove.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Someone with no name yet, teen or adult, no allergies"].exists)

        add.tap()
        let nuts = app.buttons["Nuts allergy"]
        XCTAssertTrue(nuts.waitForExistence(timeout: 5))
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

    /// The last keys can reach the field a moment after `typeText` is over.
    @MainActor
    private func waitForValue(_ value: String, in field: XCUIElement) {
        let holdsIt = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: field)
        XCTAssertEqual(XCTWaiter.wait(for: [holdsIt], timeout: 10), .completed, "It holds \(field.value ?? "nothing")")
    }

    /// With its return key, which says "Done".
    @MainActor
    private func putKeyboardAway(in app: XCUIApplication) {
        waitForKeyboard(in: app)
        app.keyboards.buttons["Done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard stayed")
    }

    @MainActor
    private func choose(_ chip: XCUIElement, in app: XCUIApplication) {
        reveal(chip, in: app)
        chip.tap()
        XCTAssertTrue(chip.isSelected, "\(chip) was not chosen")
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
