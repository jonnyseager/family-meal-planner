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
        let previous = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = appearance
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = previous }

        let app = XCUIApplication()
        app.launchArguments = ["-signedOut"]
        if let contentSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
        }
        app.launch()
        XCUIDevice.shared.appearance = appearance

        let send = app.buttons["Email me a code"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        waitForAppearance(appearance)
        let smallPrint = app.staticTexts["smallPrint"]
        capture("\(name)-start", app: app, downTo: smallPrint)

        let email = app.textFields["Email"]
        reveal(email, in: app)
        email.tap()
        email.typeText("parent@example.com\n")
        XCTAssertTrue(app.buttons["Sending the code"].waitForExistence(timeout: 3), "Sending is not shown")

        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["We've sent a 6-digit code to parent@example.com."].exists)
        capture("\(name)-code", app: app, downTo: smallPrint)

        let code = app.textFields["6-digit code"]
        reveal(code, in: app)
        let beforePad = signIn.frame
        code.tap()
        code.typeText("123 456")
        reveal(signIn, in: app)
        let different = app.buttons["Use a different email"]
        let settled = waitUntilStill(signIn)
        let gap = different.frame.minY - settled.maxY
        print("T6 \(name): Sign in at \(beforePad) before the pad, \(settled) with it; pads: \(pads(app))")
        // A button that moves as the pad comes and goes can leave another under the finger.
        // At the largest text size the screen has to scroll to show the field.
        if contentSize == nil {
            XCTAssertEqual(settled.minY, beforePad.minY, accuracy: 0.5, "The pad moved Sign in")
        }
        // One tap, with the pad still open.
        signIn.tap()
        let checking = app.buttons["Checking the code"]
        let didSignIn = checking.waitForExistence(timeout: 3)
        print("T6 \(name): one tap \(didSignIn ? "signed in" : "did NOT sign in"); pads: \(pads(app))")
        if !didSignIn {
            let screen = send.exists ? "start screen" : "code screen"
            print("T6 \(name): after the tap: \(screen), Sign in at \(signIn.exists ? signIn.frame : .null)")
        }
        XCTAssertTrue(didSignIn, "One tap on Sign in did not sign in")
        // The spinner takes the words' place and moves nothing.
        XCTAssertEqual(checking.frame.width, settled.width, accuracy: 0.5)
        XCTAssertEqual(checking.frame.height, settled.height, accuracy: 0.5)
        XCTAssertEqual(different.frame.minY - checking.frame.maxY, gap, accuracy: 0.5)
        add(screenshot(named: "\(name)-checking-01"))
        XCTAssertTrue(app.staticTexts["That code didn't work. Check the email or send a new one."]
            .waitForExistence(timeout: 15))

        reveal(different, in: app)
        capture("\(name)-bad-code", app: app, downTo: smallPrint)
        reveal(different, in: app)
        different.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
    }

    /// Waits for the element to stop moving, as it does while a keyboard arrives.
    @MainActor
    private func waitUntilStill(_ element: XCUIElement) -> CGRect {
        var last = element.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.5)
            let now = element.frame
            if now == last { return now }
            last = now
        }
        XCTFail("\(element) did not stop moving")
        return last
    }

    /// Where the keyboards are, the iPad's pop-up number pad among them.
    @MainActor
    private func pads(_ app: XCUIApplication) -> [CGRect] {
        app.otherElements.matching(identifier: "UIKeyboardLayoutStar Preview").allElementsBoundByIndex.map(\.frame)
    }

    @MainActor
    private func screenshot(named name: String) -> XCTAttachment {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(device)-\(name)"
        shot.lifetime = .keepAlways
        return shot
    }

    @MainActor
    private func waitForAppearance(_ appearance: XCUIDevice.Appearance) {
        let deadline = Date.now.addingTimeInterval(60)
        while (GalleryScreenshots.edgeBrightness() < 0.5) != (appearance == .dark) {
            guard Date.now < deadline else { return XCTFail("The app did not switch appearance") }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// Scrolls until the element can be tapped. Drags stay above where a keyboard would be.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for direction in [true, false] {
            for _ in 0..<8 where !element.isHittable {
                drag(app, up: direction)
            }
        }
        XCTAssertTrue(element.isHittable, "\(element) cannot be reached")
    }

    /// A screenshot of each screenful, from the top to `end`, leaving the screen at the bottom.
    @MainActor
    private func capture(_ name: String, app: XCUIApplication, downTo end: XCUIElement) {
        // Away with the keyboard, then to the top.
        drag(app, up: false)
        for _ in 0..<6 where app.staticTexts["Meal Planner"].frame.minY < 40 {
            drag(app, up: false)
        }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let scroll = app.scrollViews.firstMatch
        for page in 1...8 {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = String(format: "%@-%@-%02d", device, name, page)
            shot.lifetime = .keepAlways
            add(shot)
            if end.frame.maxY <= scroll.frame.maxY { return }
            drag(app, up: true)
        }
        XCTFail("The bottom of \(name) was not reached")
    }

    @MainActor
    private func drag(_ app: XCUIApplication, up: Bool) {
        let scroll = app.scrollViews.firstMatch
        scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.5 : 0.15)).press(
            forDuration: 0.05,
            thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.15 : 0.5)),
            withVelocity: .slow,
            thenHoldForDuration: 0.3
        )
    }
}
