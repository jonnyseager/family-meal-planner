#if DEBUG
import notify
import os

/// Stands in for the sign-in service, so that UI tests and screenshots never use the network.
/// Launch a Debug build with `-signedOut` (see `offlineModel`). Every code sends, and none of them works.
/// Both take a few seconds, as a slow connection would, so that the waiting can be seen.
/// With a `hold` each instead waits to be released, and so does signing out.
struct OfflineAuth: AuthServicing {
    private struct Session {
        var isSignedIn: Bool
        /// Everyone following `sessionChanges`.
        var followers: [AsyncStream<Bool>.Continuation] = []
    }

    private let session: OSAllocatedUnfairLock<Session>
    /// If not, signing out fails as offline.
    private let canSignOut: Bool
    private let hold: OfflineHold?

    init(isSignedIn: Bool = false, canSignOut: Bool = true, hold: OfflineHold? = nil) {
        session = OSAllocatedUnfairLock(initialState: Session(isSignedIn: isSignedIn))
        self.canSignOut = canSignOut
        self.hold = hold
    }

    var sessionChanges: AsyncStream<Bool> {
        AsyncStream { continuation in
            session.withLock {
                continuation.yield($0.isSignedIn)
                $0.followers.append(continuation)
            }
        }
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws { throw ServiceError.offline }
    func sendEmailCode(to email: String) async throws { try await wait() }
    func verifyEmailCode(email: String, code: String) async throws {
        try await wait()
        throw ServiceError.emailCodeDoesNotWork
    }
    func signOut() async throws {
        try await hold?.wait()
        guard canSignOut else { throw ServiceError.offline }
        session.withLock { session in
            session.isSignedIn = false
            session.followers.forEach { $0.yield(false) }
        }
    }

    private func wait() async throws {
        guard let hold else { return try await Task.sleep(for: .seconds(3)) }
        try await hold.wait()
    }
}

/// Holds a call until a test releases it.
struct OfflineHold {
    private let releaseToken: Int32

    init() {
        var token: Int32 = 0
        notify_register_check("uk.familymealplanner.offline.release", &token)
        // A first check always says yes. Spent here, so that only a release counts.
        var posted: Int32 = 0
        notify_check(token, &posted)
        releaseToken = token
    }

    func wait() async throws {
        // A release posted before this is kept until the check, so none is lost. The limit stops a
        // test that never releases from leaving the app waiting. It is well past the 60 seconds
        // XCTest itself can wait after a tap, or the call would be over before the test looked.
        let limit = ContinuousClock.now + .seconds(300)
        var posted: Int32 = 0
        while notify_check(releaseToken, &posted) == 0, posted == 0, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
#endif
