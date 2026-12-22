import Foundation
import Supabase

protocol AuthServicing: Sendable {
    /// Whether someone is signed in: the current answer first, then each change.
    var sessionChanges: AsyncStream<Bool> { get }
    func signInWithApple(idToken: String, rawNonce: String) async throws
    func sendEmailCode(to email: String) async throws
    func verifyEmailCode(email: String, code: String) async throws
    func signOut() async throws
}

/// The six digits of an emailed code, however it was typed or pasted.
func normaliseEmailCode(_ raw: String) -> String? {
    // By scalar: an invisible character after a digit is part of the same Character.
    let digits = String(String.UnicodeScalarView(raw.unicodeScalars.filter { ("0"..."9").contains($0) }))
    return digits.count == 6 ? digits : nil
}

final class AuthService: AuthServicing {
    private let auth: AuthClient

    init(auth: AuthClient = supabase.auth) {
        self.auth = auth
    }

    /// A stored session counts as signed in even when it has expired, so opening the app offline
    /// doesn't look like signing out. The client refreshes it, and reports signed out if the server
    /// refuses. This relies on `emitLocalSessionAsInitialSession`.
    var sessionChanges: AsyncStream<Bool> {
        let auth = auth
        return AsyncStream { continuation in
            let task = Task {
                var last: Bool?
                for await (event, session) in auth.authStateChanges {
                    let signedIn = session != nil
                    // Token refreshes and profile updates don't change the answer. A sign-in is
                    // passed on even so: the app may have gone to signed out by itself.
                    if signedIn != last || event == .signedIn { continuation.yield(signedIn) }
                    last = signedIn
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws {
        try await serviceCall {
            _ = try await auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: idToken, nonce: rawNonce)
            )
        }
    }

    func sendEmailCode(to email: String) async throws {
        try await serviceCall {
            try await auth.signInWithOTP(email: email, shouldCreateUser: true)
        }
    }

    func verifyEmailCode(email: String, code: String) async throws {
        try await serviceCall {
            _ = try await auth.verifyOTP(email: email, token: code, type: .email)
        }
    }

    /// Signs out this device only.
    func signOut() async throws {
        var failure: ServiceError?
        do {
            try await serviceCall {
                try await auth.signOut(scope: .local)
            }
        } catch let error as ServiceError {
            failure = error
        }
        // The stored session decides, not the request. The client forgets it before telling the
        // server, so a request that fails, such as when offline, is nothing to report. It also only
        // logs a failure to delete it, which would leave the next launch signed in.
        if auth.currentSession != nil { throw failure ?? .unexpected("session still stored") }
    }
}
