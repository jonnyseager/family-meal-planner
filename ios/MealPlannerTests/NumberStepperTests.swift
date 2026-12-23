import SwiftUI
import Testing
@testable import MealPlanner

@MainActor
struct NumberStepperTests {
    @Test func itStaysInItsRangeAtBothEnds() {
        let range = 10...500
        #expect(NumberStepper.stepped(60, by: 5, in: range) == 65)
        #expect(NumberStepper.stepped(60, by: -5, in: range) == 55)
        #expect(NumberStepper.stepped(495, by: 5, in: range) == 500)
        #expect(NumberStepper.stepped(500, by: 5, in: range) == 500)
        #expect(NumberStepper.stepped(498, by: 5, in: range) == 500)
        #expect(NumberStepper.stepped(15, by: -5, in: range) == 10)
        #expect(NumberStepper.stepped(10, by: -5, in: range) == 10)
        #expect(NumberStepper.stepped(12, by: -5, in: range) == 10)
    }

    /// The buttons are the tallest thing on the line in small text.
    @Test(arguments: [NumberStepper.Style.row, .large], [DynamicTypeSize.xSmall, .large])
    func itsButtonsAreNeverTooSmallToTap(style: NumberStepper.Style, typeSize: DynamicTypeSize) throws {
        #expect(NumberStepper.buttonSize(scaled: 0) >= 44)
        #expect(try size(of: 60, style: style, across: 353, typeSize: typeSize).height >= 44)
    }

    /// The buttons would move from under a finger if a longer number needed another arrangement.
    @Test(arguments: [280, 335, 382], [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility5])
    func theLargeOneIsTheSameSizeWhateverItSays(width: CGFloat, typeSize: DynamicTypeSize) throws {
        let sizes = try [10, 60, 95, 100, 500].map {
            try size(of: $0, style: .large, across: width, typeSize: typeSize)
        }
        #expect(sizes.allSatisfy { $0 == sizes[0] })
        #expect(sizes[0].width <= width + 0.5, "Its number is cut off")
    }

    private func size(
        of value: Int, style: NumberStepper.Style, across width: CGFloat, typeSize: DynamicTypeSize
    ) throws -> CGSize {
        let stepper = NumberStepper(
            value: .constant(value), range: 10...500, step: 5, label: "Weekly food budget", style: style
        ) { "£\($0)" }
        let renderer = ImageRenderer(content: stepper.environment(\.dynamicTypeSize, typeSize))
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        return try #require(renderer.uiImage).size
    }
}
