import SwiftUI
import Testing
@testable import MealPlanner

/// Which tab is in front. What is on each is in `FamilyTests`, on screen.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class MainTabTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "MainTabTests-\(UUID())"
    private let defaults: UserDefaults
    private let app: AppModel

    init() {
        defaults = UserDefaults(suiteName: suite)!
        app = AppModel(auth: auth, households: households, defaults: defaults)
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    @Test func thereAreFourInThisOrder() async throws {
        let window = try await tabs()
        defer { window.isHidden = true }
        #expect(try #require(window.tabs).tabs.map(\.title) == ["Week", "Shop", "Family", "Recipes"])
    }

    @Test func opensOnWeek() async throws {
        let window = try await tabs()
        defer { window.isHidden = true }
        #expect(window.frontTab == "Week")
    }

    /// "Your family was already set up. ... Check everyone's allergies."
    @Test func opensOnFamilyWithSomethingToSay() async throws {
        leaveAnswersBehind()
        let window = try await tabs()
        defer { window.isHidden = true }
        #expect(app.setupNotice == .alreadySetUp)
        #expect(window.frontTab == "Family")
    }

    @Test func movesToFamilyWhenThereIsSomethingToSay() async throws {
        let window = try await tabs()
        defer { window.isHidden = true }
        leaveAnswersBehind()
        await app.refresh()
        #expect(app.setupNotice == .alreadySetUp)
        await eventually { window.frontTab == "Family" }

        // And stays there once it has been read.
        app.dismissSetupNotice()
        try await Task.sleep(for: .milliseconds(200))
        #expect(window.frontTab == "Family")
    }

    /// In a window 1024 wide or less an iPad lays its sidebar over the page, which hid two people and their
    /// allergies. These are an iPad mini, an 11-inch and a 13-inch held upright, and windows on either side of
    /// where that changes.
    @Test(arguments: [(744, false), (800, false), (834, false), (1000, false), (1024, false),
                      (1025, true), (1032, true), (1210, true), (1376, true)] as [(CGFloat, Bool)])
    func theSidebarIsOnlyWhereItGoesBesideThePage(width: CGFloat, isThere: Bool) {
        #expect(MainTabView.hasRoomForSidebar(width: width) == isThere)
    }

    /// Answers that were never sent, in a household that turns out to have a family already.
    private func leaveAnswersBehind() {
        SetupDraft(people: [DraftPerson(name: "Sam")]).save(to: defaults)
    }

    /// The whole app in a window, for an adult whose family is set up.
    private func tabs() async throws -> UIWindow {
        await households.set(members: [member("Sam")])
        await households.set(household: summary(memberCount: 1))
        auth.send(true)
        let window = try host(RootView(app: app))
        await eventually { window.frontTab != nil }
        return window
    }

    /// Waits for what the app does by itself. Bounded, so that it fails instead of hanging.
    private func eventually(_ condition: () -> Bool) async {
        for _ in 0..<1000 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Timed out")
    }
}

private extension UIWindow {
    /// What a `TabView` is made of.
    var tabs: UITabBarController? { rootViewController?.first(UITabBarController.self) }
    var frontTab: String? { tabs?.selectedViewController?.tabBarItem.title }
}

private extension UIViewController {
    /// The first of a kind, this one or any inside it.
    func first<Found: UIViewController>(_ kind: Found.Type) -> Found? {
        self as? Found ?? children.lazy.compactMap { $0.first(kind) }.first
    }
}
