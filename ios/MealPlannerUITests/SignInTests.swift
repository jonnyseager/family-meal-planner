import notify
import XCTest

/// Signs in as far as is possible offline, keeping a picture of each screen.
/// `-signedOut` swaps in a sign-in service that never uses the network, and `-holdCalls` has it
/// hold each call until `releaseCall`, so that the waiting is there to be seen however slow the Mac.
final class SignInTests: XCTestCase {
    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        turnOnItsSideIfAsked()
    }

    @MainActor
    func testLight() {
        walkThrough("light", appearance: .light)
    }

    @MainActor
    func testDark() {
        walkThrough("dark", appearance: .dark)
    }

    @MainActor
    func testDarkAtLargestTextSize() {
        walkThrough("dark-ax5", appearance: .dark, contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    /// An iPad turned with the keyboard up: what was typed stays, and it and the button move clear
    /// of the keyboard.
    @MainActor
    func testTurningKeepsTheAddress() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "An iPhone does not turn")
        let app = launch(["-signedOut"], appearance: .light, contentSize: nil)
        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        reveal(email, in: app)
        email.tap()
        email.typeText("parent@example.com")
        waitForKeyboard(in: app)

        let wasWide = app.frame.width > app.frame.height
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = restingOrientation == .portrait ? .landscapeLeft : .portrait
        let send = app.buttons["Email me a code"]
        _ = waitUntilStill(send)
        // Before the checks, so that a failure has its picture.
        add(screenshot(named: "turned-keyboard-01"))
        XCTAssertNotEqual(app.frame.width > app.frame.height, wasWide, "The device did not turn")

        XCTAssertEqual(email.value as? String, "parent@example.com")
        assertAboveKeyboard(email, in: app)
        assertAboveKeyboard(send, in: app)
    }

    @MainActor
    private func walkThrough(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let app = launch(["-signedOut", "-holdCalls"], appearance: appearance, contentSize: contentSize)

        let send = app.buttons["Email me a code"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        let top = app.staticTexts["Meal Planner"]
        waitForAppearance(appearance, beside: top)
        let smallPrint = app.staticTexts["smallPrint"]
        capture("\(name)-start", app: app, top: top, downTo: smallPrint)

        // Where the pad is a full-width one and nothing has to scroll to fit.
        let isPhoneAtDefaultSize = contentSize == nil && UIDevice.current.userInterfaceIdiom == .phone

        let email = app.textFields["Email"]
        reveal(email, in: app)
        email.tap()
        // Half an address first, sent from the keyboard.
        email.typeText("parent\n")
        let wrong = app.staticTexts["Enter your email address, like name@example.com."].firstMatch
        XCTAssertTrue(wrong.waitForExistence(timeout: 5))
        // The keyboard is not asserted gone: after its Send it stays up now and then, a known
        // fault. A tap as it is on its way out can be lost, so it is given time to go first, and
        // then the field is tapped again, so that it is certainly up.
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
        reveal(email, in: app)
        _ = waitUntilStill(email)
        email.tap()
        waitForKeyboard(in: app)
        if contentSize == nil {
            assertAboveKeyboard(wrong, in: app)
        } else {
            bringOnScreen(wrong, in: app)
        }
        add(screenshot(named: "\(name)-wrong-email-01"))
        email.typeText("@example.com\n")
        XCTAssertTrue(app.buttons["Sending the code"].waitForExistence(timeout: 15), "Sending is not shown")
        add(screenshot(named: "\(name)-sending-01"))
        releaseCall()

        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["We've sent a 6-digit code to parent@example.com."].exists)
        // The app's name and the small print belong to the first screen.
        let heading = app.staticTexts["Check your email"]
        XCTAssertTrue(heading.exists)
        let different = app.buttons["Use a different email"]
        capture("\(name)-code", app: app, top: heading, downTo: different)

        let code = app.textFields["6-digit code"]
        reveal(code, in: app)
        code.tap()
        // The space is dropped, as it is from a code copied out of the email.
        code.typeText("123 ")
        waitForKeyboard(in: app)
        if isPhoneAtDefaultSize {
            assertAboveKeyboard(signIn, in: app)
        }
        add(screenshot(named: "\(name)-pad-up-01"))

        // The sixth digit is enough: no tap on Sign in. After `typeText` the pad may be on its way
        // out or back, and a tap on a key then can be lost, so it is given time to settle.
        Thread.sleep(forTimeInterval: 2)
        waitForKeyboard(in: app)
        tapKeys("456", in: app)
        let checking = app.buttons["Checking the code"]
        XCTAssertTrue(checking.waitForExistence(timeout: 15), "The complete code was not checked")
        add(screenshot(named: "\(name)-auto-checking-01"))
        releaseCall()
        let refused = app.staticTexts["That code didn't work. Check the email or send a new one."]
        XCTAssertTrue(refused.waitForExistence(timeout: 15), "The complete code was not checked")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The pad stayed up")

        // With the pad closed, one tap checks the same code again.
        reveal(signIn, in: app)
        let button = waitUntilStill(signIn)
        signIn.tap()
        XCTAssertTrue(checking.waitForExistence(timeout: 15), "One tap on Sign in did not check the code")
        // The spinner takes the words' place and the button keeps its size. The message above it
        // goes, which moves the top of a sheet held at the bottom, but not the button.
        let spinner = checking.frame
        XCTAssertEqual(spinner.width, button.width, accuracy: 0.5)
        XCTAssertEqual(spinner.height, button.height, accuracy: 0.5)
        if isPhoneAtDefaultSize {
            XCTAssertEqual(spinner.minY, button.minY, accuracy: 0.5)
        }
        add(screenshot(named: "\(name)-checking-01"))
        releaseCall()
        XCTAssertTrue(refused.waitForExistence(timeout: 15))

        reveal(different, in: app)
        capture("\(name)-bad-code", app: app, top: heading, downTo: different)

        // Editing the code takes the message away.
        reveal(code, in: app)
        code.tap()
        code.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(refused.waitForNonExistence(timeout: 5), "The message stayed")

        if isPhoneAtDefaultSize {
            // A swipe down on the sheet puts the pad away and keeps what was typed.
            waitForKeyboard(in: app)
            _ = waitUntilStill(heading)
            heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
                forDuration: 0.05,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "A swipe did not close the pad")
            XCTAssertEqual(code.value as? String, "12345")
        } else {
            // On an iPad `typeText` sends the pad away and back, which moves the card. `reveal`
            // must not look for the link until the pad is back, or it looks where the link was.
            waitForKeyboard(in: app)
            _ = waitUntilStill(different)
        }

        reveal(different, in: app)
        _ = waitUntilStill(different)
        different.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
    }

    /// Types on the pad's own keys, as a finger does. `typeText` counts as a hardware keyboard: iOS
    /// puts the pad away for it, and brings it back when that keyboard goes. When the field lets go
    /// in between, as it does at the sixth digit, iOS can bring the pad back for no field at all,
    /// and then nothing closes it.
    @MainActor
    private func tapKeys(_ digits: String, in app: XCUIApplication) {
        for digit in digits {
            app.keyboards.keys[String(digit)].firstMatch.tap()
        }
    }

    /// Lets the call the app is holding finish. Only once its spinner has been seen.
    private func releaseCall() {
        notify_post("uk.familymealplanner.offline.release")
    }
}
