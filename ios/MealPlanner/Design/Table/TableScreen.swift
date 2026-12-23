import SwiftUI

/// What you read and tap on a welcome screen: a sheet at the bottom of a narrow window,
/// a card in the middle of a wide one.
struct TableScreen<Content: View>: View {
    private let error: String?
    private let content: Content
    /// The room there is with no keyboard up, and the home indicator below it.
    @State private var screenHeight: CGFloat = 0
    @State private var homeIndicator: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `error` is what the content's `ErrorNote` says, so that a new one is scrolled into view.
    init(error: String? = nil, @ViewBuilder content: () -> Content) {
        self.error = error
        self.content = content()
    }

    var body: some View {
        GeometryReader { space in
            // One tree for sheet and card, with only values changing: an `if` round the content
            // would lose what was typed as the window changed shape.
            let isCard = TableLayout.isCard(width: space.size.width)
            let keyboardIsUp = space.size.height < screenHeight - 1
            ScrollView {
                sheet(isCard: isCard, keyboardIsUp: keyboardIsUp)
                    // The table that shows above the sheet before anything scrolls.
                    .padding(.top, isCard ? Space.xl : typeSize.isAccessibilitySize ? 88 : Space.xl)
                    .padding(.bottom, isCard ? Space.xl : 0)
                    .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: isCard ? .center : .bottom)
            }
            .scrollDismissesKeyboard(.interactively)
            .tableScrolling(to: error)
        }
        .background {
            Color.clear
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { screenHeight = $0 }
                .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { homeIndicator = $0 }
                .ignoresSafeArea(.keyboard)
        }
    }

    private func sheet(isCard: Bool, keyboardIsUp: Bool) -> some View {
        // The home indicator is room enough, when there is one and no keyboard over it.
        let sheetBottom: CGFloat = homeIndicator > 0 && !keyboardIsUp ? 0 : 20
        return VStack(alignment: .leading, spacing: Space.l) {
            content
        }
        // No wider than the Apple button can be.
        .frame(maxWidth: 375, alignment: .leading)
        .padding(.horizontal, isCard ? Space.xxl : 20)
        .padding(.top, isCard ? 36 : Space.xl)
        .padding(.bottom, isCard ? Space.xxl : sheetBottom)
        .frame(maxWidth: isCard ? 460 : .infinity)
        .tableSheet(isCard: isCard)
    }
}

extension View {
    /// The sheet, or the card, that this is written on.
    func tableSheet(isCard: Bool) -> some View {
        modifier(TableSheet(isCard: isCard))
    }

    /// How the scroll view of a welcome screen, or of family setup, behaves: what scrolls is cut off
    /// under the clock but not above the home indicator, and a new `error`, said by an `ErrorNote`,
    /// is scrolled into view. `startsUnderClock` is for dishes that lie there until it is scrolled.
    func tableScrolling(to error: String?, startsUnderClock: Bool = false) -> some View {
        modifier(TableScrolling(error: error, startsUnderClock: startsUnderClock))
    }
}

private struct TableSheet: ViewModifier {
    let isCard: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let top = isCard ? Radius.panel : Radius.sheet
        let bottom = isCard ? Radius.panel : 0
        content.background {
            UnevenRoundedRectangle(
                topLeadingRadius: top,
                bottomLeadingRadius: bottom,
                bottomTrailingRadius: bottom,
                topTrailingRadius: top
            )
            .fill(Palette.background)
            .shadow(
                color: Palette.shadow.opacity(isCard ? 0.36 : isDark ? 0.5 : 0.18),
                radius: isCard ? 30 : isDark ? 17 : 15,
                y: isCard ? 24 : -10
            )
            // A sheet runs on under the home indicator, and further as it bounces.
            .padding(.bottom, isCard ? 0 : -500)
        }
    }
}

private struct TableScrolling: ViewModifier {
    let error: String?
    let startsUnderClock: Bool
    /// How much is left of what lay under the clock, 1 to 0. Gone before any words get there.
    @State private var underClock: CGFloat = 1

    func body(content: Content) -> some View {
        ScrollViewReader { scroller in
            content
                .scrollClipDisabled()
                .onScrollGeometryChange(for: CGFloat.self) { scroll in
                    min(max(1 - (scroll.contentOffset.y + scroll.contentInsets.top) / 40, 0), 1)
                } action: { underClock = $1 }
                .mask {
                    Rectangle()
                        .padding(.bottom, -500)
                        .overlay(alignment: .top) {
                            Rectangle()
                                .frame(height: 200)
                                .offset(y: -200)
                                .opacity(startsUnderClock ? underClock : 0)
                        }
                }
                .onChange(of: error, initial: true) {
                    guard error != nil else { return }
                    // After the layout that puts the note there.
                    Task { scroller.scrollTo(ErrorNote.scrollID) }
                }
        }
    }
}
