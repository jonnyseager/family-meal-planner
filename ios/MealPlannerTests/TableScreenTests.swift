import SwiftUI
import Testing
@testable import MealPlanner

@MainActor
struct TableScreenTests {
    /// What a screen holds of its own, as a field's text is held.
    private struct Typing: View {
        let appeared: () -> Void
        @State private var text = ""

        var body: some View {
            TextField("Name", text: $text)
                .frame(height: 44)
                .onAppear(perform: appeared)
        }
    }

    /// An iPad turned or resized while someone types: sheet becomes card and back, and what was
    /// typed stays.
    @Test func theContentSurvivesTheWindowChangingShape() async throws {
        var appearances = 0
        let screen = TableScreen { Typing { appearances += 1 } }
        let window = try host(screen, size: CGSize(width: 800, height: 700))
        defer { window.isHidden = true }
        try await layOut(window)

        let field = try #require(window.first(UITextField.self))
        #expect(field.becomeFirstResponder())
        field.insertText("Sam")
        try await layOut(window)

        for width in [400.0, 800.0] {
            window.frame.size.width = width
            try await layOut(window)
            #expect(window.first(UITextField.self)?.text == "Sam", "At \(width) wide")
            #expect(appearances == 1, "At \(width) wide")
        }
    }

    private func layOut(_ window: UIWindow) async throws {
        window.layoutIfNeeded()
        // SwiftUI catches up on a later turn of the run loop.
        try await Task.sleep(for: .milliseconds(200))
    }
}
