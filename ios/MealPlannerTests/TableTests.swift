import SwiftUI
import Testing
@testable import MealPlanner

@MainActor
struct TableTests {
    @Observable
    final class Words {
        var isSecond = false
    }

    struct Swap: View {
        let words: Words

        var body: some View {
            VStack {
                if words.isSecond {
                    Color.clear.frame(width: 100, height: 50).wordsOnCloth()
                } else {
                    Color.clear.frame(width: 200, height: 80).wordsOnCloth()
                }
            }
        }
    }

    /// The old view goes after the new one has said where it is: it must not take that with it.
    @Test func theViewThatGoesLeavesTheNewOnesWords() async throws {
        let table = Table()
        let words = Words()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Swap(words: words).environment(table))
        window.isHidden = false
        defer { window.isHidden = true }

        try await Task.sleep(for: .milliseconds(200))
        #expect(table.words?.size == CGSize(width: 200, height: 80))
        words.isSecond = true
        try await Task.sleep(for: .milliseconds(1000))
        #expect(table.words?.size == CGSize(width: 100, height: 50))
    }
}
