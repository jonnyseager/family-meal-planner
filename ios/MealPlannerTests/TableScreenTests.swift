import SwiftUI
import Testing
@testable import MealPlanner

@MainActor
struct TableScreenTests {
    /// An iPad turned or resized while someone types: sheet becomes card and the field stays.
    @Test func theContentSurvivesTheWindowChangingShape() async throws {
        var appearances = 0
        let screen = TableScreen {
            Color.clear
                .frame(height: 44)
                .onAppear { appearances += 1 }
        }
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 700)
        window.rootViewController = UIHostingController(rootView: screen)
        window.isHidden = false
        defer { window.isHidden = true }

        try await layOut(window)
        #expect(appearances == 1)
        window.frame.size.width = 400
        try await layOut(window)
        #expect(appearances == 1)
    }

    private func layOut(_ window: UIWindow) async throws {
        window.layoutIfNeeded()
        // SwiftUI catches up on a later turn of the run loop.
        try await Task.sleep(for: .milliseconds(200))
    }
}
