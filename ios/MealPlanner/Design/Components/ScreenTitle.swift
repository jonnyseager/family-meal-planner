import SwiftUI

/// The heading of a welcome screen.
struct ScreenTitle: View {
    private let text: String
    private let isLarge: Bool

    /// `isLarge` is for words on the cloth of a wide window.
    init(_ text: String, isLarge: Bool = false) {
        self.text = text
        self.isLarge = isLarge
    }

    var body: some View {
        Text(text)
            .font(isLarge ? .wideTitleRubik : .largeTitleRubik)
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
