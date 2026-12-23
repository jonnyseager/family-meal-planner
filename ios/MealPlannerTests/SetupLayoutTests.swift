import CoreGraphics
import Testing
@testable import MealPlanner

struct SetupLayoutTests {
    @Test func shapes() {
        #expect(SetupLayout.shape(for: CGSize(width: 393, height: 852)) == .sheet)
        #expect(SetupLayout.shape(for: CGSize(width: 599, height: 1000)) == .sheet)
        #expect(SetupLayout.shape(for: CGSize(width: 1210, height: 834)) == .cardBeside)
        #expect(SetupLayout.shape(for: CGSize(width: 834, height: 1210)) == .cardUnder)
        #expect(SetupLayout.shape(for: CGSize(width: 600, height: 600)) == .cardUnder)
    }

    @Test func theTableGivesWayFirst() {
        #expect(SetupLayout.tableHeight(available: 852, drawn: 578, minimum: 300, sheet: 250) == 578)
        #expect(SetupLayout.tableHeight(available: 852, drawn: 578, minimum: 300, sheet: 400) == 452)
        #expect(SetupLayout.tableHeight(available: 667, drawn: 578, minimum: 300, sheet: 500) == 300)
    }

    /// A family that needs more than the picture's table has it, and the screen scrolls.
    @Test func theTableIsNeverTooShortForTheFamily() {
        #expect(SetupLayout.tableHeight(available: 852, drawn: 578, minimum: 640, sheet: 250) == 640)
    }

    /// Whether everyone has a place or is in a list must not change under someone who is typing.
    @Test func typingANameSettlesNothingUntilDone() {
        var word = WordWidth()
        word.measure(100, isPersonOpen: false)
        word.measure(300, isPersonOpen: true)
        #expect(word.deciding(isPersonOpen: true) == 100)
        #expect(word.drawn == 300)

        // Done, and then someone else's details.
        #expect(word.deciding(isPersonOpen: false) == 300)
        word.measure(word.drawn, isPersonOpen: false)
        #expect(word.deciding(isPersonOpen: true) == 300)
    }
}
