import SwiftUI

@main
struct MealPlannerApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-gallery") {
                ComponentGallery()
            } else if ProcessInfo.processInfo.arguments.contains("-signedOut") {
                RootView(auth: OfflineAuth())
            } else {
                RootView(auth: AuthService())
            }
            #else
            RootView(auth: AuthService())
            #endif
        }
    }
}
