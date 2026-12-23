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

    @Observable
    final class Screens {
        var hasMoved = false
        @ObservationIgnored var hand: Hand?
        var isCovered = false
        var isTyping = true
        var isGone = false
    }

    /// Two screens in turn, as `RootView` shows one phase after another.
    struct Turn: View {
        let screens: Screens

        var body: some View {
            Group {
                if screens.hasMoved {
                    Color.clear.tableScene(.start)
                } else {
                    Leaving(screens: screens)
                }
            }
        }
    }

    /// What a screen has in hand of its own.
    @Observable
    final class Hand {
        var isBusy = true
    }

    /// A screen that holds its own state and watches it, as `CreateOrJoinView` does.
    struct Leaving: View {
        let screens: Screens
        @State private var hand = Hand()

        var body: some View {
            ZStack {
                if hand.isBusy {
                    Color.clear.tableScene(.signIn)
                } else {
                    Color.clear.tableScene(.loading)
                }
            }
            .onChange(of: hand.isBusy) {}
            .onAppear { screens.hand = hand }
        }
    }

    /// A screen with another that can go over it, and the first can go from under.
    struct Stack: View {
        let screens: Screens

        var body: some View {
            ZStack {
                if !screens.isGone {
                    Color.clear.tableScene(screens.isTyping ? .join : .codeResting)
                }
                if screens.isCovered {
                    Color.clear.tableScene(.who)
                }
            }
        }
    }

    private func host(_ view: some View, on table: MealPlanner.Table) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view.environment(table))
        window.isHidden = false
        return window
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(500))
    }

    /// In one update the screen that is going changes branch, from its own state, and is replaced.
    @Test func theScreenThatGoesDoesNotLayTheTableForTheNewOne() async throws {
        let table = Table()
        let screens = Screens()
        let window = try host(Turn(screens: screens), on: table)
        defer { window.isHidden = true }

        try await settle()
        #expect(table.scene == .signIn)
        // In this order, as a join that works changes the phase and then what is in hand.
        screens.hasMoved = true
        try #require(screens.hand).isBusy = false
        try await settle()
        #expect(table.scene == .start)
    }

    /// A code screen loses focus as another goes over it.
    @Test func aChangeOfSceneDoesNotTakeTheTableFromAScreenThatAskedLater() async throws {
        let table = Table()
        let screens = Screens()
        let window = try host(Stack(screens: screens), on: table)
        defer { window.isHidden = true }

        try await settle()
        screens.isCovered = true
        try await settle()
        #expect(table.scene == .who)
        screens.isTyping = false
        try await settle()
        #expect(table.scene == .who)
        // With the later one gone, the earlier one's table as it is now.
        screens.isCovered = false
        try await settle()
        #expect(table.scene == .codeResting)
    }

    @Test func theLastScreenGoingLeavesTheTableAsItWas() async throws {
        let table = Table()
        let screens = Screens()
        let window = try host(Stack(screens: screens), on: table)
        defer { window.isHidden = true }

        try await settle()
        screens.isGone = true
        try await settle()
        #expect(table.scene == .join)
    }
}
