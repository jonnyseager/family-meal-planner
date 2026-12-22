import XCTest

/// Captures the whole component gallery, one screenful at a time.
final class GalleryScreenshots: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLight() {
        capture("light", appearance: .light)
    }

    @MainActor
    func testDark() {
        capture("dark", appearance: .dark)
    }

    @MainActor
    func testDarkAtLargestTextSize() {
        capture("dark-ax5", appearance: .dark, contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor
    private func capture(_ name: String, appearance: XCUIDevice.Appearance, contentSize: String? = nil) {
        let previous = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = appearance
        // A teardown block also runs when an assertion fails; `defer` does not.
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = previous }

        let app = XCUIApplication()
        app.launchArguments = ["-gallery"]
        if let contentSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
        }
        app.launch()
        // Again once the app is up: set only before launch, it did not reach the app.
        XCUIDevice.shared.appearance = appearance

        let scroll = app.scrollViews.firstMatch
        let end = app.staticTexts["galleryEnd"]
        XCTAssertTrue(end.waitForExistence(timeout: 10))
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"

        // The warm background is very light in one appearance and very dark in the other.
        // A busy simulator can take a while to redraw.
        let deadline = Date.now.addingTimeInterval(60)
        while (Self.edgeBrightness() < 0.5) != (appearance == .dark) {
            guard Date.now < deadline else { return XCTFail("The app did not switch appearance") }
            Thread.sleep(forTimeInterval: 1)
        }

        for page in 1...30 {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = String(format: "%@-%@-%02d", device, name, page)
            shot.lifetime = .keepAlways
            add(shot)

            if end.frame.maxY <= scroll.frame.maxY { return }
            // A slow drag that holds at the end, so the scroll has no momentum
            // and each page overlaps the last.
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8)).press(
                forDuration: 0.05,
                thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.2)),
                withVelocity: .slow,
                thenHoldForDuration: 0.3
            )
        }
        XCTFail("The end of the gallery was not reached")
    }

    /// Brightness, 0 to 1, of the screen halfway down its left edge, which is bare background.
    @MainActor
    private static func edgeBrightness() -> CGFloat {
        guard let image = XCUIScreen.main.screenshot().image.cgImage,
              let pixel = image.cropping(to: CGRect(x: 4, y: image.height / 2, width: 1, height: 1))
        else { return 0 }
        var rgba = [UInt8](repeating: 0, count: 4)
        rgba.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return (CGFloat(rgba[0]) + CGFloat(rgba[1]) + CGFloat(rgba[2])) / (3 * 255)
    }
}
