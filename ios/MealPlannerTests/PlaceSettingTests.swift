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
        let app = try #require(offlineModel(arguments: ["-signedIn", "crowd"]))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 700)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(
            rootView: WhichIsYouView(app: app).environment(\.dynamicTypeSize, .large)
        )
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let sam = try #require(columns(of: Palette.people[0], in: image), "Sam's circle is not drawn")
        let alex = try #require(columns(of: Palette.people[1], in: image), "Alex's circle is not drawn")
        // Each ring is 7 wider than its circle.
        #expect(sam.lowerBound >= 7)
        #expect(alex.upperBound <= 320 - 1 - 7)
    }

    private func height(of name: String, width: Double) -> CGFloat {
        fit(PlaceSetting(name: name, index: 0, isBusy: false), width: width).height
    }

    private func fit(_ view: some View, width: Double) -> CGSize {
        UIHostingController(rootView: view.environment(\.dynamicTypeSize, .accessibility5))
            .sizeThatFits(in: CGSize(width: width, height: 2000))
    }

    /// The leftmost to the rightmost column of the picture that has `colour` in it.
    private func columns(of colour: Color, in image: UIImage) -> ClosedRange<Int>? {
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
        let found = (0..<width).filter { x in
            (0..<height).contains { y in
                let at = (y * width + x) * 4
                return (0..<3).allSatisfy { abs(Int(rgba[at + $0]) - wanted[$0]) <= 3 }
            }
        }
        guard let first = found.first, let last = found.last else { return nil }
        return first...last
    }
}
