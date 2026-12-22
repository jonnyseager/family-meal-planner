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

        let signIn = app.buttons["Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["We've sent a 6-digit code to parent@example.com."].exists)
        capture("\(name)-code", app: app, downTo: smallPrint)

        let code = app.textFields["6-digit code"]
        reveal(code, in: app)
        code.tap()
        code.typeText("123 456")
        reveal(signIn, in: app)
        signIn.tap()
        XCTAssertTrue(app.staticTexts["That code didn't work. Check the email or send a new one."]
            .waitForExistence(timeout: 5))

        let different = app.buttons["Use a different email"]
        reveal(different, in: app)
        capture("\(name)-bad-code", app: app, downTo: smallPrint)
        reveal(different, in: app)
        different.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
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
