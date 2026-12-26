import notify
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

    /// The way up the device is for this run. `TEST_RUNNER_ON_ITS_SIDE=1 xcodebuild ...` runs the
    /// screens with it on its side.
    var restingOrientation: UIDeviceOrientation {
        ProcessInfo.processInfo.environment["ON_ITS_SIDE"] == "1" ? .landscapeLeft : .portrait
    }

    /// Turns the device before the app is launched, if asked to, and back afterwards. Without the
    /// environment value the device is left alone.
    @MainActor
    func turnOnItsSideIfAsked() {
        guard restingOrientation != .portrait else { return }
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = restingOrientation
    }

    /// Waits for the element to stop moving, as it does while a keyboard arrives. Never for less than half
    /// a second, which is also longer than setup ignores touches for when its step changes or someone's
    /// details open or close.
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

    /// Waits for the element to look the same twice running. One that fades never moves, so its frame can't tell.
    @MainActor
    func waitUntilDrawn(_ element: XCUIElement) {
        func pixels() -> Data? { element.screenshot().image.cgImage?.dataProvider?.data as Data? }
        var last = pixels()
        XCTAssertNotNil(last, "\(element) has no picture")
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.5)
            let now = pixels()
            if now == last { return }
            last = now
        }
        XCTFail("\(element) did not stop changing")
    }

    @MainActor
    func screenshot(named name: String) -> XCTAttachment {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(device)-\(name)"
        shot.lifetime = .keepAlways
        return shot
    }

    /// Waits for the screen behind `element` to be drawn in the appearance asked for. Sampled just
    /// left of it, which is sheet, card or bare cloth; the edge of the screen may be a dish.
    @MainActor
    func waitForAppearance(_ appearance: XCUIDevice.Appearance, beside element: XCUIElement) {
        let deadline = Date.now.addingTimeInterval(60)
        while (Self.brightness(at: CGPoint(x: element.frame.minX - 6, y: element.frame.midY)) < 0.5)
            != (appearance == .dark) {
            guard Date.now < deadline else { return XCTFail("The app did not switch appearance") }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// A plate lies under `point`, given on the 393 by 852 screen that the phone's tables are drawn
    /// at: a rim, clear of food. Accessibility cannot see a dish, so this waits for the point to be
    /// clearly darker than cloth, which needs the light appearance.
    ///
    /// Only on a phone at least 800 points tall, where the points were read off. On a shorter
    /// screen the rims are elsewhere, and there is bare cloth under some by design.
    @MainActor
    func assertDish(at point: CGPoint, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let screen = app.frame
        guard UIDevice.current.userInterfaceIdiom == .phone, screen.height >= 800 else { return }
        let scaled = CGPoint(x: point.x * screen.width / 393, y: point.y * screen.height / 852)
        let deadline = Date.now.addingTimeInterval(5)
        while Self.brightness(at: scaled) >= 0.6 {
            guard Date.now < deadline else { return XCTFail("No dish at \(scaled)", file: file, line: line) }
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// Brightness, 0 to 1, of the screen at a point.
    @MainActor
    private static func brightness(at point: CGPoint) -> CGFloat {
        brightness(downFrom: point, points: 1)[0]
    }

    /// Brightness of each point in a line straight down the screen. Drawing the picture turns it
    /// the right way up.
    @MainActor
    static func brightness(downFrom point: CGPoint, points: Int) -> [CGFloat] {
        let image = XCUIScreen.main.screenshot().image
        var rgba = [UInt8](repeating: 0, count: 4 * points)
        rgba.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: 1, height: points, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            // UIKit draws from the top left, a bitmap context from the bottom left.
            context.translateBy(x: 0, y: CGFloat(points))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            image.draw(at: CGPoint(x: -point.x, y: -point.y))
            UIGraphicsPopContext()
        }
        return stride(from: 0, to: rgba.count, by: 4).map { start in
            rgba[start..<start + 3].reduce(0) { $0 + CGFloat($1) } / (3 * 255)
        }
    }

    /// Waits for the keyboard to be up, wholly on screen and still. It exists from before it
    /// slides in, and just after typing iOS can put it away and bring it back, so one that is
    /// missing is only not there yet.
    @MainActor
    func waitForKeyboard(in app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        let deadline = Date.now.addingTimeInterval(20)
        var last: CGRect?
        repeat {
            // A snapshot, which throws when the keyboard is missing: reading `frame` then fails.
            let now = try? keyboard.snapshot().frame
            if let now, now == last, now.height > 0, app.frame.contains(now) { return }
            last = now
            Thread.sleep(forTimeInterval: 0.5)
        } while Date.now < deadline
        XCTFail("The keyboard did not arrive")
    }

    /// Types on the pad's own keys, as a finger does. `typeText` counts as a hardware keyboard: iOS
    /// puts the pad away for it, and brings it back when that keyboard goes. When the field lets go
    /// in between, as it does at the sixth digit, iOS can bring the pad back for no field at all,
    /// and then nothing closes it.
    @MainActor
    func tapKeys(_ text: String, in app: XCUIApplication) {
        for key in text {
            app.keyboards.keys[String(key)].firstMatch.tap()
        }
    }

    /// The last keys can reach the field a moment after they were typed.
    @MainActor
    func waitForValue(_ value: String, in field: XCUIElement) {
        let holdsIt = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: field)
        XCTAssertEqual(XCTWaiter.wait(for: [holdsIt], timeout: 10), .completed, "It holds \(field.value ?? "nothing")")
    }

    /// The element is on screen, clear of the keyboard. By frames: an `ErrorNote` never counts
    /// as hittable, even in plain view, so `reveal` is no use on one either.
    @MainActor
    func assertAboveKeyboard(_ element: XCUIElement, in app: XCUIApplication) {
        waitForKeyboard(in: app)
        guard let top = keyboardTop(in: app) else { return XCTFail("The keyboard went") }
        let frame = waitUntilStill(element)
        XCTAssertGreaterThanOrEqual(frame.minY, 0, "\(element) is off the top of the screen")
        XCTAssertLessThanOrEqual(frame.maxY, top, "\(element) is behind the keyboard")
    }

    /// Scrolls until the whole element is on screen, and clear of the keyboard if one is up, which
    /// stays up. By frames, for what is never hittable. `top` is how far down its middle has to be, which is
    /// where a tap lands. The status bar is up to 62 points tall, and a tap on that only scrolls the page. The
    /// edge of what is tapped may be under it.
    @MainActor
    func bringOnScreen(_ element: XCUIElement, middleBelow top: CGFloat = 0, in app: XCUIApplication) {
        let screen = app.frame
        let keyboard = app.keyboards.firstMatch
        let hadKeyboard = keyboard.exists
        if hadKeyboard { waitForKeyboard(in: app) }
        let bottom = (hadKeyboard ? keyboardTop(in: app) : nil) ?? screen.maxY
        var frame = element.frame
        for _ in 0..<8 where !screen.contains(frame) || frame.midY < top || frame.maxY > bottom {
            // No further than it is off by: a drag of the usual length can take a tall element
            // from one edge right past the other, where little is left above a keyboard.
            let by = frame.maxY > bottom ? frame.maxY - bottom : max(top - frame.midY, -frame.minY)
            drag(app, up: frame.maxY > bottom, distance: max(by, 40) + 20)
            frame = waitUntilStill(element)
        }
        XCTAssertTrue(screen.contains(frame), "\(element) is not on screen")
        XCTAssertGreaterThanOrEqual(frame.midY, top, "A tap on \(element) would land too near the top")
        XCTAssertLessThanOrEqual(frame.maxY, bottom, "\(element) is behind the keyboard")
        if hadKeyboard {
            let keys = keyboard.exists ? (try? keyboard.snapshot().frame) : nil
            XCTAssertTrue(keys.map { $0.maxY <= screen.maxY } ?? false, "The keyboard went")
        }
    }

    /// The highest point a keyboard covers. A phone's is drawn up to 17 points above its frame,
    /// and the bar of suggestions, above the keys, is not part of that frame at all. An iPad's bar
    /// is 55 tall, is not always there to be asked, and nothing is drawn above it.
    @MainActor
    private func keyboardTop(in app: XCUIApplication) -> CGFloat? {
        // Snapshots, which throw when the thing is missing: a keyboard can go at any moment, and
        // reading `frame` then fails. Each is asked first whether it is there, as a snapshot of
        // something that is not takes two seconds to say so.
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists, let keys = try? keyboard.snapshot().frame else { return nil }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        var top = keys.minY - (isPad ? 55 : 0)
        let bar = app.otherElements["SystemInputAssistantView"].firstMatch
        if bar.exists, let frame = try? bar.snapshot().frame, frame.height > 0 { top = min(top, frame.minY) }
        return isPad ? top : top - 17
    }

    /// Scrolls until the element can be tapped, and clear of the home bar if the page goes that far.
    @MainActor
    func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for direction in [true, false] {
            for _ in 0..<8 where !element.isHittable {
                drag(app, up: direction)
            }
        }
        XCTAssertTrue(element.isHittable, "\(element) cannot be reached")
        clearOfHomeBar(element, in: app)
    }

    /// `tap()` touches the middle of the part of an element that is on screen. Half off the bottom, that
    /// is where the home bar is. One tap there did nothing, with the home bar fading in from the moment
    /// of the touch. It has not been made to happen again.
    @MainActor
    private func clearOfHomeBar(_ element: XCUIElement, in app: XCUIApplication) {
        let screen = app.frame
        // None on an iPhone with a Home button, which is a much squatter one.
        let isTall = max(screen.width, screen.height) > 2 * min(screen.width, screen.height)
        let bar: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 20 : isTall ? 34 : 0
        // Looked at afresh each time, as a drag now and then moves nothing. A few times at most: a page
        // at its end stays where it is, and that is no failure.
        for _ in 0..<3 {
            let under = element.frame.intersection(screen).midY - (screen.maxY - bar)
            guard under > 0 else { return }
            // Further than it is under by, as the first points of a drag scroll nothing.
            drag(app, up: true, distance: under + 40)
            _ = waitUntilStill(element)
        }
    }

    /// Drags down at least once, and until `top` is clear of the status bar.
    @MainActor
    func scrollToTop(_ app: XCUIApplication, top: XCUIElement) {
        drag(app, up: false)
        for _ in 0..<6 where top.frame.minY < 40 {
            drag(app, up: false)
        }
    }

    /// A screenshot of each screenful, from `top` to `end`, leaving the screen at the bottom.
    @MainActor
    func capture(_ name: String, app: XCUIApplication, top: XCUIElement, downTo end: XCUIElement) {
        // Away with the keyboard, then to the top.
        scrollToTop(app, top: top)
        let scroll = app.scrollViews.firstMatch
        // Nine people in the largest text take 11 on the smallest iPhone.
        for page in 1...16 {
            add(screenshot(named: String(format: "%@-%02d", name, page)))
            if end.frame.maxY <= scroll.frame.maxY { return }
            drag(app, up: true)
        }
        XCTFail("The bottom of \(name) was not reached")
    }

    /// Drags within the half of the screen that is clear of a keyboard, or higher still where one
    /// covers more than that, as it does on an iPad on its side.
    @MainActor
    fileprivate func drag(_ app: XCUIApplication, up: Bool, distance: CGFloat = .infinity) {
        let scroll = app.scrollViews.firstMatch
        var low = 0.5
        if let top = keyboardTop(in: app) {
            let frame = scroll.frame
            // Starting just clear of it: a drag that begins on the bar above the keys scrolls nothing.
            low = min(low, (top - 20 - frame.minY) / frame.height)
        }
        var high = min(0.15, low / 3)
        high = max(high, low - distance / scroll.frame.height)
        // It goes on behind an iPad's sidebar, where a drag scrolls nothing.
        let page = CGVector(dx: max(0, pageLeft(in: app) - scroll.frame.minX), dy: 0)
        func spot(_ height: Double) -> XCUICoordinate {
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: height)).withOffset(page)
        }
        spot(up ? low : high).press(
            forDuration: 0.05,
            thenDragTo: spot(up ? high : low),
            withVelocity: .slow,
            thenHoldForDuration: 0.3
        )
    }
}

/// The app's tabs.
extension XCTestCase {
    /// Once a family is set up the app opens on Week.
    @MainActor
    func waitForWeek(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            app.staticTexts["Your family is set up"].waitForExistence(timeout: 10), "Week did not come up",
            file: file, line: line
        )
    }

    /// In the bar at the bottom of an iPhone, or in the sidebar or the bar at the top of an iPad.
    @MainActor
    func tab(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let inBar = app.tabBars.buttons[name]
        if inBar.exists { return inBar }
        let inSidebar = app.cells[name]
        return inSidebar.exists ? inSidebar : app.buttons[name].firstMatch
    }

    @MainActor
    func openFamily(in app: XCUIApplication) {
        waitForWeek(in: app)
        tab("Family", in: app).tap()
        XCTAssertTrue(app.scrollViews.staticTexts["Family"].waitForExistence(timeout: 5))
    }

    /// Where a tab's page starts: the edge of the window, or of an iPad's sidebar.
    @MainActor
    func pageLeft(in app: XCUIApplication) -> CGFloat {
        guard app.cells["Week"].exists else { return app.windows.firstMatch.frame.minX }
        return app.collectionViews.firstMatch.frame.maxX
    }

    /// Drags to the end of the page, where the whole element is above the tab bar and not behind it.
    @MainActor
    func assertScrollsClearOfTabBar(
        _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let bar = app.tabBars.firstMatch
        let bottom = bar.exists ? bar.frame.minY : app.frame.maxY
        for _ in 0..<12 where element.frame.maxY > bottom { drag(app, up: true) }
        XCTAssertLessThanOrEqual(waitUntilStill(element).maxY, bottom, "It stays behind the bar", file: file, line: line)
        XCTAssertGreaterThan(element.frame.minY, 0, file: file, line: line)
    }
}

/// The app's window on an iPad.
extension XCTestCase {
    /// Drags the corner of the window until it is about so big, and gives where it is then. Its frame and
    /// those of what is in it are on the screen; `app.frame` always starts at zero.
    @MainActor
    @discardableResult
    func resizeWindow(of app: XCUIApplication, to size: CGSize) -> CGRect {
        var frame = app.windows.firstMatch.frame
        // A drag comes out up to 10 off, and on a busy Mac one can fall short or do nothing. Held upright a
        // window loses more height than was asked.
        for _ in 0..<4 where abs(frame.width - size.width) > 20 || abs(frame.height - size.height) > 150 {
            frame = dragCorner(of: app, to: size)
        }
        return frame
    }

    /// Makes the window the whole screen again. The app would keep the one it has, even when launched afresh.
    @MainActor
    func fillScreen(with app: XCUIApplication) {
        // On its side the home screen's frame can still be the upright one.
        let sides = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.size
        let (short, long) = (min(sides.width, sides.height), max(sides.width, sides.height))
        let isOnItsSide = XCUIDevice.shared.orientation.isLandscape
        let screen = CGSize(width: isOnItsSide ? long : short, height: isOnItsSide ? short : long)
        var size = app.windows.firstMatch.frame.size
        for _ in 0..<4 where size != screen {
            // Past its edges, or a drag that falls short leaves it a little smaller.
            size = dragCorner(of: app, to: CGSize(width: screen.width + 25, height: screen.height + 25)).size
        }
        XCTAssertEqual(size, screen, "The window was left small")
    }

    @MainActor
    private func dragCorner(of app: XCUIApplication, to size: CGSize) -> CGRect {
        let window = app.windows.firstMatch
        let frame = window.frame
        let corner = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.maxX - 5, dy: frame.maxY - 5))
        // The window stays in the middle of the screen, so its other side moves as far.
        let move = CGVector(dx: (size.width - frame.width) / 2, dy: size.height - frame.height)
        corner.press(
            forDuration: 0.3, thenDragTo: corner.withOffset(move), withVelocity: .slow, thenHoldForDuration: 0.5
        )
        return waitUntilStill(window)
    }
}

/// What XCTest makes its own taps with. Not in its headers, so a new Xcode may name them otherwise.
@objc private protocol TouchMaker {
    @objc(initForTouchAtPoint:offset:) func touch(at point: CGPoint, from start: TimeInterval) -> AnyObject
    @objc(liftUpAtOffset:) func lift(at end: TimeInterval)
    @objc(initWithName:interfaceOrientation:) func record(named: String, orientation: Int) -> AnyObject
    @objc(addPointerEventPath:) func add(_ touch: AnyObject)
    @objc(synthesizeWithError:) func send() throws
}

extension XCTestCase {
    /// Two touches a fifth of a second apart, as someone who double taps by habit makes them. XCTest's
    /// own calls can't: between two `tap()`s it waits for the app to be still, and the second touch of a
    /// `doubleTap()` goes down in the instant that the first lifts, before the app has done anything.
    /// - Parameter whileBusy: Whether the app is held up first, so that both are waiting when it gets to them.
    @MainActor
    func touchTwice(
        _ element: XCUIElement, at spot: CGVector, in app: XCUIApplication, whileBusy: Bool = false
    ) throws {
        let point = element.coordinate(withNormalizedOffset: spot).screenPoint
        // Time with no touch in it is left out, so one on the bare edge of the window fills it.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.8))
            .withOffset(CGVector(dx: 3, dy: 0)).screenPoint
        if whileBusy { notify_post("uk.familymealplanner.offline.busy") }
        try touch([(point, 0, 0.03), (edge, 0.035, 0.195), (point, 0.2, 0.23)])
    }

    /// One touch, made as the first of `touchTwice` is.
    @MainActor
    func touchOnce(_ element: XCUIElement, at spot: CGVector) throws {
        try touch([(element.coordinate(withNormalizedOffset: spot).screenPoint, 0, 0.03)])
    }

    /// A finger that rests on `first` while another taps `second`, and lifts after it. Both come down at
    /// once: with one touch already down, XCTest also makes a later one as the first starts.
    /// - Parameter lift: How long after the tap, in seconds.
    @MainActor
    func rest(on first: XCUIElement, whileTapping second: XCUIElement, thenLiftAfter lift: TimeInterval) throws {
        let middle = CGVector(dx: 0.5, dy: 0.5)
        try touch([
            (first.coordinate(withNormalizedOffset: middle).screenPoint, 0, 0.05 + lift),
            (second.coordinate(withNormalizedOffset: middle).screenPoint, 0, 0.05),
        ])
    }

    /// Makes touches at these points of the screen, each from one time to another, in seconds.
    @MainActor
    private func touch(_ touches: [(point: CGPoint, start: TimeInterval, end: TimeInterval)]) throws {
        func make(_ name: String) throws -> any TouchMaker {
            let kind = try XCTUnwrap(NSClassFromString(name), "This Xcode has no \(name)") as AnyObject
            let new = try XCTUnwrap(kind.perform(NSSelectorFromString("alloc")))
            return unsafeBitCast(new.takeUnretainedValue(), to: (any TouchMaker).self)
        }
        // The numbers for which way up it is are the same for a device and its screen.
        let record = unsafeBitCast(
            try make("XCSynthesizedEventRecord")
                .record(named: "Touches", orientation: max(XCUIDevice.shared.orientation.rawValue, 1)),
            to: (any TouchMaker).self
        )
        for (point, start, end) in touches {
            let touch = try make("XCPointerEventPath").touch(at: point, from: start)
            unsafeBitCast(touch, to: (any TouchMaker).self).lift(at: end)
            record.add(touch)
        }
        try record.send()
    }

    /// `file` too, or a failure would be put on that line of this file.
    @MainActor
    func assertAlert(
        _ title: String, saying message: String, buttons: [String], in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let alert = app.alerts[title]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "\"\(title)\" was not said", file: file, line: line)
        XCTAssertTrue(alert.staticTexts[message].exists, "It says something else", file: file, line: line)
        XCTAssertEqual(
            Set(alert.buttons.allElementsBoundByIndex.map(\.label)), Set(buttons), file: file, line: line
        )
    }

    /// Answers the alert that is up, and waits for it to go.
    @MainActor
    func answer(_ button: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.alerts.buttons[button].tap()
        XCTAssertTrue(
            app.alerts.firstMatch.waitForNonExistence(timeout: 5), "The alert stayed", file: file, line: line
        )
    }

    /// Lets the call the app is holding finish. Only once its spinner has been seen.
    func releaseCall() {
        notify_post("uk.familymealplanner.offline.release")
    }

    /// How many times the app has sent a family since it was launched, with any it is still holding.
    func familySends() -> UInt64 {
        var token: Int32 = 0
        var sends: UInt64 = 0
        notify_register_check("uk.familymealplanner.offline.sends", &token)
        notify_get_state(token, &sends)
        notify_cancel(token)
        return sends
    }
}

/// The way through family setup.
extension XCTestCase {
    /// The title of the last step.
    var check: String { "Check everyone's allergies" }
    /// Its switch.
    var checked: String { "I've checked everyone's allergies" }

    @MainActor
    func goOn(from button: String = "Next", to heading: String, in app: XCUIApplication) {
        let next = app.buttons[button]
        reveal(next, in: app)
        XCTAssertTrue(next.isEnabled)
        next.tap()
        XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5), "\"\(heading)\" did not come")
        _ = waitUntilStill(app.staticTexts[heading])
    }

    @MainActor
    func choose(_ chip: XCUIElement, in app: XCUIApplication) {
        reveal(chip, in: app)
        chip.tap()
        XCTAssertTrue(chip.isSelected, "\(chip) was not chosen")
    }

    /// From the family to the allergy check: Leo is out at lunchtime, and the shop is Aldi. With a
    /// name for them, a picture of each step.
    @MainActor
    func answerTheRest(in app: XCUIApplication, pictures: String? = nil) {
        func keep(_ step: String) {
            if let pictures { add(screenshot(named: "\(pictures)-\(step)")) }
        }
        goOn(from: "That's everyone", to: "Which meals do you usually eat together?", in: app)
        keep("07-meals")
        goOn(to: "On school and work days, who's out at lunchtime?", in: app)
        choose(app.buttons["Leo"], in: app)
        // His plate fades.
        if pictures != nil { waitUntilDrawn(app.buttons["Leo"]) }
        keep("08-lunch")
        goOn(to: "How many snacks a day?", in: app)
        keep("09-snacks")
        goOn(to: "Where do you usually do your big shop?", in: app)
        choose(app.buttons["Aldi"], in: app)
        keep("10-shop")
        goOn(to: "What's your food budget for the week?", in: app)
        keep("11-budget")
        goOn(to: check, in: app)
    }

    @MainActor
    func tick(in app: XCUIApplication) {
        let checked = app.switches[self.checked]
        reveal(checked, in: app)
        checked.tap()
        waitForValue("1", in: checked)
    }
}
