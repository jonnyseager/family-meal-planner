import Foundation

/// Household invite codes, as `create_invite` makes them.
enum InviteCode {
    /// No O, I, 0 or 1, which are easy to misread.
    static let alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

    /// The code in its stored form, or nil if it can't be one.
    static func normalise(_ raw: String) -> String? {
        let code = raw.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard code.count == 6, code.allSatisfy(alphabet.contains) else { return nil }
        return code
    }

    /// The code from a `mealplanner://join/CODE` link.
    static func fromURL(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == "mealplanner", url.host()?.lowercased() == "join",
              url.pathComponents.count == 2 else { return nil }
        return normalise(url.pathComponents[1])
    }
}
