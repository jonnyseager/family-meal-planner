import SwiftUI

/// A short screen of choices: a narrow column, centred when it fits and scrolling when it doesn't.
struct CentredScreen<Content: View>: View {
    @ViewBuilder let content: Content
    /// The room there is with no keyboard up.
    @State private var screenHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                content
            }
            // No wider than the Apple button can be.
            .frame(maxWidth: 375)
            .padding(Space.xl)
            // Centred when it fits, from the top when it has to scroll. Centred on the whole
            // screen: centred on what a keyboard leaves, a button would move as it came and went.
            .frame(maxWidth: .infinity, minHeight: screenHeight)
        }
        .background {
            Color.clear
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { screenHeight = $0 }
                .ignoresSafeArea(.keyboard)
        }
        .scrollDismissesKeyboard(.interactively)
        // Keeps scrolled content from running under the status bar.
        .clipped()
        .background(Palette.background)
    }
}

/// The heading of such a screen.
struct ScreenTitle: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.largeTitleRubik)
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
