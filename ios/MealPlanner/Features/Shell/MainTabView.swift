import SwiftUI

/// In the order they are shown.
enum AppTab: CaseIterable { case week, shop, family, recipes }

/// The app once a family is set up: a bar at the bottom of an iPhone, a sidebar on an iPad with room.
struct MainTabView: View {
    let app: AppModel
    let leaving: LeavingModel
    @State private var tab: AppTab

    init(app: AppModel, leaving: LeavingModel) {
        self.app = app
        self.leaving = leaving
        _tab = State(initialValue: Self.tab(toSay: app.setupNotice) ?? .week)
    }

    var body: some View {
        GeometryReader { space in
            TabView(selection: $tab) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    Tab(tab.title, systemImage: tab.systemImage, value: tab) { screen(for: tab) }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            // A sidebar over the page would hide the allergies of whoever is under it. Where there is no room
            // beside the page the app opens with the bar at the top, and the sidebar is a button on it.
            .defaultAdaptableTabBarPlacement(
                Self.hasRoomForSidebar(width: space.size.width) ? .sidebar : .tabBar
            )
        }
        .onChange(of: app.setupNotice) {
            if let wanted = Self.tab(toSay: $1) { tab = wanted }
        }
    }

    /// The widest window in which the system lays the sidebar over the page, from resizing the app on an iPad
    /// Pro 11-inch with iPadOS 27.3: over it at 1024, beside it at 1025.
    private static let widestWithSidebarOver: CGFloat = 1024

    /// Whether the sidebar goes beside the page, in a window of any height. The page then has at least 745,
    /// which is as much as the whole of an iPad mini held upright: enough for a dish and someone on each side.
    static func hasRoomForSidebar(width: CGFloat) -> Bool { width > widestWithSidebarOver }

    /// "Check everyone's allergies" is said over the page that has them.
    private static func tab(toSay notice: SetupNotice?) -> AppTab? {
        notice == .alreadySetUp ? .family : nil
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .week:
            ComingLaterView(
                title: tab.title, dish: .traybake, heading: "Your family is set up",
                line: "Weekly plans arrive in the next build."
            )
        case .shop:
            ComingLaterView(
                title: tab.title, dish: .sandwich, heading: "Nothing to buy yet",
                line: "Your shopping list arrives with weekly plans."
            )
        case .family:
            FamilyView(app: app, leaving: leaving)
        case .recipes:
            ComingLaterView(
                title: tab.title, dish: .porridge, heading: "No recipes yet",
                line: "They arrive in a later build."
            )
        }
    }
}

extension AppTab {
    var title: String {
        switch self {
        case .week: "Week"
        case .shop: "Shop"
        case .family: "Family"
        case .recipes: "Recipes"
        }
    }

    fileprivate var systemImage: String {
        switch self {
        case .week: "calendar"
        case .shop: "cart"
        case .family: "person.2"
        case .recipes: "book"
        }
    }
}
