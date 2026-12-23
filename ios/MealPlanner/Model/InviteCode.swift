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

    /// The code from among the words of a copied message: six long and all from the alphabet. The
    /// first with a digit, failing that the first written wholly in capitals.
    static func amongWords(_ raw: String) -> String? {
        let words = raw.unicodeScalars.map(Character.init)
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
            .map { String($0) }
        let possible = words.filter { $0.count == 6 && $0.uppercased().allSatisfy(alphabet.contains) }
        let code = possible.first { $0.contains(where: \.isNumber) } ?? possible.first { $0 == $0.uppercased() }
        return code?.uppercased()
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
