import CryptoKit
import Foundation

/// The one-off value that ties an Apple sign-in request to the token it returns.
/// The raw value goes to Supabase, its hash goes to Apple.
enum AppleNonce {
    private static let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")

    static func random(length: Int = 32) -> String {
        // The system generator is cryptographically secure.
        String((0..<length).map { _ in characters.randomElement()! })
    }

    static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
