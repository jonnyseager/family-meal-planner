import SwiftUI
import Testing
@testable import MealPlanner

@MainActor
struct PlaceSettingTests {
    /// The coloured circle and its ring.
    private static let setting: CGFloat = 120 + 2 * 7

    /// The column of places is 362 wide on a 402 point screen, and 335 on a 375 point one.
    @Test(arguments: [("Christopher", 362.0), ("Grandma", 335.0)])
    func aWordTooWideForTheSpaceBesideGoesUnderItsCircle(name: String, width: Double) {
        // Beside the circle a short name adds nothing to the height.
        #expect(abs(height(of: "Sam", width: width) - Self.setting) < 1)
        // Under it: the setting, the gap, and the name on one line.
        let line = fit(
            Text(name).font(.custom("Rubik", size: 22, relativeTo: .title).weight(.semibold)).fixedSize(),
            width: width
        ).height
        let long = height(of: name, width: width)
        #expect(long > Self.setting + Space.m + line * 0.8)
        #expect(long < Self.setting + Space.m + line * 1.5)
    }

    /// A small iPhone with Display Zoom. Found by the colours of the first row's two circles.
    @Test func twoPlacesAndTheirRingsFitAWindow320Wide() async throws {
        let image = try await picture(of: "crowd", width: 320, typeSize: .large)
        let sam = try #require(circle(of: Palette.people[0], in: image), "Sam's circle is not drawn")
        let alex = try #require(circle(of: Palette.people[1], in: image), "Alex's circle is not drawn")
        // Each ring is 7 wider than its circle.
        #expect(sam.minX >= 7)
        #expect(alex.maxX <= 320 - 7)
    }

    /// "Christopher" at a large size that is not an accessibility one is wider than a narrow place,
    /// so the whole screen is one column, with the name whole under its circle.
    @Test func aNameTooWideForItsPlaceMakesOneColumn() async throws {
        let circles = try await circles(for: "longname", width: 320, typeSize: .xxLarge)
        #expect(circles.second.minY > circles.first.maxY, "Still two across")
        // Under the first circle: the ring, 12, the name, 20, and the next ring.
        let line = fit(
            Text("Christopher").font(.custom("Rubik", size: 22, relativeTo: .title).weight(.semibold)).fixedSize(),
            width: 320, typeSize: .xxLarge
        ).height
        let label = circles.second.minY - circles.first.maxY - 7 - Space.m - 20 - 7
        #expect(label > line * 0.8)
        #expect(label < line * 1.5, "The name is on more than one line")
    }

    /// At 402 wide the places are the phone's, and "Christopher" outgrows one only at the largest
    /// size that is not an accessibility one. The one column has room for the name beside its circle.
    @Test func aNameTooWideForAPhonesPlaceGoesBesideItsCircle() async throws {
        let circles = try await circles(for: "longname", width: 402, typeSize: .xxxLarge)
        #expect(circles.second.minY > circles.first.maxY, "Still two across")
        // A row is then the setting alone, 120 and its ring, and 20 to the next: the name adds no height.
        let pitch = circles.second.minY - circles.first.minY
        #expect(abs(pitch - (120 + 2 * 7 + 20)) < 2, "The name is not beside its circle")
    }

    @Test func theSameNamesAtTheUsualSizeStayTwoAcross() async throws {
        let circles = try await circles(for: "longname", width: 320, typeSize: .large)
        #expect(abs(circles.second.minY - circles.first.minY) < 2)
        #expect(circles.second.minX > circles.first.maxX)
    }

    /// Every word of "Grandma and Grandad" fits a place, so it wraps and nothing else changes.
    @Test func aLongNameOfShortWordsStaysTwoAcross() async throws {
        let circles = try await circles(for: "crowd", width: 402, typeSize: .large)
        #expect(abs(circles.second.minY - circles.first.minY) < 2)
        #expect(circles.second.minX > circles.first.maxX)
        let one = fit(PlaceSetting(name: "Sam", index: 0, isBusy: false), width: 402, typeSize: .large)
        let several = fit(PlaceSetting(name: "Grandma and Grandad", index: 0, isBusy: false), width: 402, typeSize: .large)
        #expect(several.height > one.height + 15, "The name is not on several lines")
    }

    private func height(of name: String, width: Double) -> CGFloat {
        fit(PlaceSetting(name: name, index: 0, isBusy: false), width: width).height
    }

    private func fit(_ view: some View, width: Double, typeSize: DynamicTypeSize = .accessibility5) -> CGSize {
        UIHostingController(rootView: view.environment(\.dynamicTypeSize, typeSize))
            .sizeThatFits(in: CGSize(width: width, height: 2000))
    }

    /// Where the first two circles of "Which of these is you?" are drawn in a window so wide.
    private func circles(
        for scenario: String, width: Double, typeSize: DynamicTypeSize
    ) async throws -> (first: CGRect, second: CGRect) {
        let image = try await picture(of: scenario, width: width, typeSize: typeSize)
        return (
            try #require(circle(of: Palette.people[0], in: image), "The first circle is not drawn"),
            try #require(circle(of: Palette.people[1], in: image), "The second circle is not drawn")
        )
    }

    private func picture(of scenario: String, width: Double, typeSize: DynamicTypeSize) async throws -> UIImage {
        let app = try #require(offlineModel(arguments: ["-signedIn", scenario]))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 800)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(
            rootView: WhichIsYouView(app: app).environment(\.dynamicTypeSize, typeSize)
        )
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    /// Round the long runs of `colour`: a circle, and not the strokes of words in the same colour.
    private func circle(of colour: Color, in image: UIImage) -> CGRect? {
        let light = UITraitCollection(userInterfaceStyle: .light)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(colour).resolvedColor(with: light).getRed(&red, green: &green, blue: &blue, alpha: nil)
        let wanted = [red, green, blue].map { Int(($0 * 255).rounded()) }

        guard let picture = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let (width, height) = (picture.width, picture.height)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        rgba.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var found = CGRect.null
        for y in 0..<height {
            var run = 0
            for x in 0..<width {
                let at = (y * width + x) * 4
                let matches = (0..<3).allSatisfy { abs(Int(rgba[at + $0]) - wanted[$0]) <= 3 }
                run = matches ? run + 1 : 0
                if run >= 24 {
                    found = found.union(CGRect(x: x - run + 1, y: y, width: run, height: 1))
                }
            }
        }
        return found.isNull ? nil : found
    }
}
