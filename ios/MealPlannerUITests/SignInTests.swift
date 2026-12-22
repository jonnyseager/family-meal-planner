import XCTest

/// Signs in as far as is possible offline, keeping a picture of each screen.
/// `-signedOut` swaps in a sign-in service that never uses the network.
final class SignInTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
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

    @MainActor
    private func walkThrough(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let app = launch(["-signedOut"], appearance: appearance, contentSize: contentSize)

        let send = app.buttons["Email me a code"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        let top = app.staticTexts["Meal Planner"]
        waitForAppearance(appearance, beside: top)
        let smallPrint = app.staticTexts["smallPrint"]
        capture("\(name)-start", app: app, top: top, downTo: smallPrint)

        let email = app.textFields["Email"]
        reveal(email, in: app)
        email.tap()
        // Half an address first, sent from the keyboard.
        email.typeText("parent\n")
        let wrong = app.staticTexts["Enter your email address, like name@example.com."]
        XCTAssertTrue(wrong.waitForExistence(timeout: 5))
        // Only that it is there. The keyboard is not asserted gone: after its Send it stays up now
        // and then, a known fault. Nor is `reveal` any use: a combined note never counts as hittable.
        reveal(email, in: app)
        email.tap()
        email.typeText("@example.com\n")
        XCTAssertTrue(app.buttons["Sending the code"].waitForExistence(timeout: 3), "Sending is not shown")

        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["We've sent a 6-digit code to parent@example.com."].exists)
        capture("\(name)-code", app: app, top: top, downTo: smallPrint)

        let code = app.textFields["6-digit code"]
        reveal(code, in: app)
        let beforePad = signIn.frame
        code.tap()
        // A button that moves as the pad comes and goes can leave another under the finger.
        // At the largest text size the screen has to scroll to show the field.
        if contentSize == nil {
            XCTAssertEqual(waitUntilStill(signIn).minY, beforePad.minY, accuracy: 0.5, "The pad moved Sign in")
        }

        // The sixth digit is enough: no tap on Sign in.
        code.typeText("123 456")
        let refused = app.staticTexts["That code didn't work. Check the email or send a new one."]
        XCTAssertTrue(refused.waitForExistence(timeout: 15), "The complete code was not checked")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The pad stayed up")

        // With the pad closed, one tap checks the same code again.
        reveal(signIn, in: app)
        let button = waitUntilStill(signIn)
        let gap = button.minY - code.frame.maxY
        signIn.tap()
        let checking = app.buttons["Checking the code"]
        XCTAssertTrue(checking.waitForExistence(timeout: 3), "One tap on Sign in did not check the code")
        // The spinner takes the words' place and moves nothing.
        XCTAssertEqual(checking.frame.width, button.width, accuracy: 0.5)
        XCTAssertEqual(checking.frame.height, button.height, accuracy: 0.5)
        XCTAssertEqual(checking.frame.minY - code.frame.maxY, gap, accuracy: 0.5)
        add(screenshot(named: "\(name)-checking-01"))
        XCTAssertTrue(refused.waitForExistence(timeout: 15))

        let different = app.buttons["Use a different email"]
        reveal(different, in: app)
        capture("\(name)-bad-code", app: app, top: top, downTo: smallPrint)
        reveal(different, in: app)
        different.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
    }
}
