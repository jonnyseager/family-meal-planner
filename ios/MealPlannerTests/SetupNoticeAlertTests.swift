import SwiftUI
import Testing
@testable import MealPlanner

// How `RootView` puts a notice up. What is owed, and when, is in `AppModelTests`.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct SetupNoticeAlertTests {
    private let auth = FakeSessions()
    private let app: AppModel

    init() {
        let defaults = UserDefaults(suiteName: "SetupNoticeAlertTests-\(UUID())")!
        SetupDraft(people: [DraftPerson(name: "Sam", allergies: [.nuts])]).save(to: defaults)
        app = AppModel(auth: auth, households: FakeHouseholds(), defaults: defaults)
    }

    /// The alert over the window, waiting up to `limit` for one.
    private func alert(in window: UIWindow, within limit: Duration) async -> UIAlertController? {
        let end = ContinuousClock.now + limit
        repeat {
            if let up = window.rootViewController?.presentedViewController as? UIAlertController,
               !up.isBeingDismissed {
                return up
            }
            try? await Task.sleep(for: .milliseconds(10))
        } while ContinuousClock.now < end
        return nil
    }

    /// Signed out with answers left over, so a notice is owed and visible.
    private func signedOut(alertGap: Duration = .milliseconds(600)) async throws -> UIWindow {
        let window = try host(RootView(app: app, alertGap: alertGap))
        auth.send(false)
        for _ in 0..<500 where app.visibleSetupNotice == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(app.visibleSetupNotice == .signedOut)
        return window
    }

    // A moment without it would be a moment in which to sign in unread.
    @Test func theFirstAlertGoesStraightUp() async throws {
        let window = try await signedOut(alertGap: .seconds(30))
        defer { window.isHidden = true }
        // Far less than the gap, and far more than a busy run needs.
        let up = await alert(in: window, within: .seconds(10))
        #expect(up?.title == "You were signed out")
    }

    @Test func aNoticeClosedWithoutOKIsPutUpAgain() async throws {
        let window = try await signedOut()
        defer { window.isHidden = true }
        let first = try #require(await alert(in: window, within: .seconds(5)))
        try await Task.sleep(for: .seconds(1))
        first.dismiss(animated: false)
        try await Task.sleep(for: .seconds(2))
        let again = await alert(in: window, within: .seconds(3))
        #expect(again != nil && again !== first)
        #expect(app.setupNotice == .signedOut)
    }
}
