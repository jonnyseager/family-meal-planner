import Foundation

/// Household invite codes, as `create_invite` makes them.
enum InviteCode {
    /// No O, I, 0 or 1, which are easy to misread.
    static let alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

    /// The code in its stored form, or nil if it can't be one.
    static func normalise(_ raw: String) -> String? {
        let kept = raw.unicodeScalars.filter { !isSeparator($0) }
        let code = String(String.UnicodeScalarView(kept)).uppercased()
        guard code.count == 6, code.allSatisfy(alphabet.contains) else { return nil }
        return code
    }

    /// Dashes, spaces and the invisible characters that come along with a pasted code.
    private static func isSeparator(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isDash || scalar.properties.isWhitespace
            || ["\u{200B}", "\u{200C}", "\u{200D}", "\u{2060}", "\u{FEFF}"].contains(scalar)
    }

    /// The code from a `mealplanner://join/CODE` link.
    static func fromURL(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == "mealplanner", url.host()?.lowercased() == "join",
              url.pathComponents.count == 2 else { return nil }
        return normalise(url.pathComponents[1])
    }
}
