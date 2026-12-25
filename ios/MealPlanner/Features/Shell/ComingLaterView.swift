import SwiftUI

/// A tab whose screen is not built yet: a dish, and when to expect it.
struct ComingLaterView: View {
    let title: String
    let dish: Dish
    let heading: String
    let line: String

    var body: some View {
        GeometryReader { space in
            let room = SetupRoom(space)
            ScrollView {
                VStack(spacing: Space.l) {
                    TabTitle(title, isLarge: room.isCard, windowButtons: room.windowButtons)
                    Spacer(minLength: 0)
                    DishPicture(dish: dish, diameter: room.isCard ? 320 : 248)
                    VStack(spacing: Space.s) {
                        Text(heading)
                            .font(.headingRubik)
                            .foregroundStyle(Palette.ink)
                        Text(line)
                            .font(.bodyText)
                            .foregroundStyle(Palette.mute)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.l)
                    .padding(.horizontal, 20)
                    // Twice as much room under it as over it.
                    Spacer(minLength: Space.xl)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.background)
    }
}

/// A tab's name at the top left of its screen, in the same place on each.
struct TabTitle<TopRight: View>: View {
    private let title: String?
    private let isLarge: Bool
    private let windowButtons: CGFloat
    private let topRight: TopRight

    /// Without a `title` only the button is there. `windowButtons` is how far in the window's own come.
    init(_ title: String?, isLarge: Bool, windowButtons: CGFloat = 0, @ViewBuilder topRight: () -> TopRight) {
        self.title = title
        self.isLarge = isLarge
        self.windowButtons = windowButtons
        self.topRight = topRight()
    }

    var body: some View {
        HStack(spacing: Space.m) {
            if let title {
                ScreenTitle(title, isLarge: isLarge)
                    .accessibilitySortPriority(ReadingOrder.title)
            }
            Spacer(minLength: 0)
            topRight
        }
        .frame(minHeight: 44)
        .padding(.leading, windowButtons)
        .padding(.horizontal, isLarge ? Space.xxl : 20)
        .padding(.top, isLarge ? Space.s : 0)
    }
}

extension TabTitle where TopRight == EmptyView {
    init(_ title: String, isLarge: Bool, windowButtons: CGFloat) {
        self.init(title, isLarge: isLarge, windowButtons: windowButtons) { EmptyView() }
    }
}

#if DEBUG
#Preview {
    ComingLaterView(
        title: "Week", dish: .traybake, heading: "Your family is set up",
        line: "Weekly plans arrive in the next build."
    )
}
#endif
