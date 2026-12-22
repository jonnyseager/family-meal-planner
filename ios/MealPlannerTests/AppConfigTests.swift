import Testing
import Foundation
@testable import MealPlanner

struct AppConfigTests {
    @Test func configIsReadFromInfoPlist() {
        #expect(AppConfig.supabaseURL.scheme == "https")
        #expect(AppConfig.supabaseKey.hasPrefix("sb_publishable_"))
    }

    @Test func debugNeverPointsAtProduction() {
        #if DEBUG
        #expect(!AppConfig.supabaseURL.absoluteString.contains("bzgjdldjfyrcyeudonvs"))
        #expect(AppConfig.supabaseURL.host()?.contains("pampszandpdnxmcklwul") == true)
        #endif
    }
}
