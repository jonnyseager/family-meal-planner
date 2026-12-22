import Foundation
import Supabase

/// Backend settings, read from Info.plist. The values come from the xcconfig
/// build settings SUPABASE_URL and SUPABASE_KEY (Debug is the ios-dev branch).
enum AppConfig {
    static let supabaseURL: URL = {
        let raw = infoString("SupabaseURL")
        guard let url = URL(string: raw), url.scheme == "https" else {
            fatalError("Info.plist key SupabaseURL is not a valid https URL: \(raw)")
        }
        return url
    }()

    static let supabaseKey: String = infoString("SupabaseKey")

    private static func infoString(_ key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty else {
            fatalError("Missing Info.plist key \(key). Check ios/Config/*.xcconfig.")
        }
        return value
    }
}

/// The one shared Supabase client.
let supabase = SupabaseClient(
    supabaseURL: AppConfig.supabaseURL,
    supabaseKey: AppConfig.supabaseKey,
    // A stored session is reported at launch even if it has expired (see AuthService).
    options: SupabaseClientOptions(auth: .init(emitLocalSessionAsInitialSession: true))
)
