import SwiftUI

/// The heading of a screen.
struct ScreenTitle: View {
    private let text: String
    private let font: Font
    private let tracking: CGFloat

    /// `isLarge` is for words on the cloth of a wide window.
    init(_ text: String, isLarge: Bool = false) {
        self.text = text
        font = isLarge ? .wideTitleRubik : .largeTitleRubik
        tracking = 0
    }

    /// A title in family setup. Set a little closer, as drawn, which keeps the first one on one
    /// line on the smallest iPhone.
    init(_ text: String, font: Font) {
        self.text = text
        self.font = font
        tracking = -0.3
    }

    var body: some View {
        Text(text)
            .font(font)
            .tracking(tracking)
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
