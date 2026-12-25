import SwiftUI

/// In the order they are shown.
enum AppTab: CaseIterable { case week, shop, family, recipes }

/// The app once a family is set up: a bar at the bottom of an iPhone, a sidebar on an iPad with room.
struct MainTabView: View {
    let app: AppModel
    @State private var tab: AppTab

    init(app: AppModel) {
        self.app = app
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
            // On an iPad held upright the sidebar can only lie over the page, which would hide the
            // allergies of whoever is under it. There the app opens with the bar at the top, and the
            // sidebar is a button on it.
            .defaultAdaptableTabBarPlacement(space.size.width > space.size.height ? .sidebar : .tabBar)
        }
        .onChange(of: app.setupNotice) {
            if let wanted = Self.tab(toSay: $1) { tab = wanted }
        }
    }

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
            FamilyView(app: app)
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
