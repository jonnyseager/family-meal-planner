import SwiftUI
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

    /// On an iPad the window's own close, shrink and grow buttons are at its top left, where "Back" is.
    /// Where there are none, "Back" is as far in as everything else, and the dots are in the middle.
    @Test(arguments: [(0, 20, 250), (78, 98, 289)]) @MainActor
    func backStartsToTheRightOfTheWindowsButtons(buttons: CGFloat, back: Int, dots: Int) throws {
        let room = SetupRoom(inside: CGSize(width: 500, height: 700), safeArea: EdgeInsets(), windowButtons: buttons)
        let bar = SetupBar(step: .together, isOnCloth: true, isLocked: false) {}
            .onTheCloth(of: room)
            .frame(width: room.inside.width)
        let pills = try pills(on: #require(ImageRenderer(content: bar).cgImage))
        try #require(pills.count == 2, "\(pills)")
        #expect(pills[0].lowerBound == back)
        #expect(abs((pills[1].lowerBound + pills[1].upperBound) / 2 - dots) <= 1, "The dots are at \(pills[1])")
    }

    /// Where something is drawn along the middle of the bar, from left to right.
    private func pills(on image: CGImage) throws -> [Range<Int>] {
        var alpha = [UInt8](repeating: 0, count: image.width)
        try alpha.withUnsafeMutableBytes { bytes in
            let line = try #require(CGContext(
                data: bytes.baseAddress, width: image.width, height: 1, bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
            ))
            // Up from the bottom, as a bitmap counts.
            line.draw(image, in: CGRect(
                x: 0, y: -SetupBar.height / 2, width: CGFloat(image.width), height: CGFloat(image.height)
            ))
        }
        var pills: [Range<Int>] = []
        for (x, alpha) in alpha.enumerated() where alpha > 128 {
            if let last = pills.last, last.upperBound == x {
                pills[pills.count - 1] = last.lowerBound..<x + 1
            } else {
                pills.append(x..<x + 1)
            }
        }
        return pills
    }
}
