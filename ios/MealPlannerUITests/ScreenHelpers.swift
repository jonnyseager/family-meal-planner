import XCTest

/// What the screen walk-throughs share.
extension XCTestCase {
    /// Launches in the given appearance and text size, putting the appearance back afterwards.
    @MainActor
    func launch(_ arguments: [String], appearance: XCUIDevice.Appearance, contentSize: String?) -> XCUIApplication {
        let previous = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = appearance
        // A teardown block also runs when an assertion fails; `defer` does not.
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = previous }

        let app = XCUIApplication()
        app.launchArguments = arguments
        if let contentSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
        }
        app.launch()
        // Again once the app is up: set only before launch, it did not reach the app.
        XCUIDevice.shared.appearance = appearance
        return app
    }

    /// Waits for the element to stop moving, as it does while a keyboard arrives.
    @MainActor
    func waitUntilStill(_ element: XCUIElement) -> CGRect {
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

    @MainActor
    func screenshot(named name: String) -> XCTAttachment {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(device)-\(name)"
        shot.lifetime = .keepAlways
        return shot
    }

    @MainActor
    func waitForAppearance(_ appearance: XCUIDevice.Appearance) {
        let deadline = Date.now.addingTimeInterval(60)
        while (GalleryScreenshots.edgeBrightness() < 0.5) != (appearance == .dark) {
            guard Date.now < deadline else { return XCTFail("The app did not switch appearance") }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// Scrolls until the element can be tapped. Drags stay above where a keyboard would be.
    @MainActor
    func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for direction in [true, false] {
            for _ in 0..<8 where !element.isHittable {
                drag(app, up: direction)
            }
        }
        XCTAssertTrue(element.isHittable, "\(element) cannot be reached")
    }

    /// A screenshot of each screenful, from `top` to `end`, leaving the screen at the bottom.
    @MainActor
    func capture(_ name: String, app: XCUIApplication, top: XCUIElement, downTo end: XCUIElement) {
        // Away with the keyboard, then to the top.
        drag(app, up: false)
        for _ in 0..<6 where top.frame.minY < 40 {
            drag(app, up: false)
        }
        let scroll = app.scrollViews.firstMatch
        for page in 1...8 {
            add(screenshot(named: String(format: "%@-%02d", name, page)))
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
