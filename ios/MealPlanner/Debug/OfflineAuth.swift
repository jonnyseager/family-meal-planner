#if DEBUG
/// Stands in for the sign-in service, so that UI tests and screenshots never use the network.
/// Launch a Debug build with `-signedOut` (see `offlineModel`). Every code sends, and none of them works.
/// Both take a few seconds, as a slow connection would, so that the waiting can be seen.
struct OfflineAuth: AuthServicing {
    var isSignedIn = false

    var sessionChanges: AsyncStream<Bool> {
        AsyncStream { $0.yield(isSignedIn) }
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws { throw ServiceError.offline }
    func sendEmailCode(to email: String) async throws { try await wait() }
    func verifyEmailCode(email: String, code: String) async throws {
        try await wait()
        throw ServiceError.emailCodeDoesNotWork
    }
    func signOut() async throws {}

    private func wait() async throws { try await Task.sleep(for: .seconds(3)) }
}
#endif
