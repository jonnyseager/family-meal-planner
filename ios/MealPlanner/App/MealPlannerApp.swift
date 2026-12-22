import SwiftUI

@main
struct MealPlannerApp: App {
    @State private var app = Self.makeModel()

    var body: some Scene {
        WindowGroup {
            root
                .onOpenURL { app.handle(url: $0) }
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-gallery") {
            ComponentGallery()
        } else {
            RootView(app: app)
        }
        #else
        RootView(app: app)
        #endif
    }

    private static func makeModel() -> AppModel {
        #if DEBUG
        if let offline = offlineModel(arguments: ProcessInfo.processInfo.arguments) { return offline }
        #endif
        return AppModel(auth: AuthService(), households: HouseholdService())
    }
}
