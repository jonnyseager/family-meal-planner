import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunches() {
        let app = XCUIApplication()
        // Signed out and offline, whatever this simulator has stored.
        app.launchArguments = ["-signedOut"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Meal Planner"].waitForExistence(timeout: 5))
    }
}
