#if DEBUG
/// Stands in for the sign-in service, so that UI tests and screenshots never use the network.
/// Launch a Debug build with `-signedOut`. Every code sends, and none of them works.
struct OfflineAuth: AuthServicing {
    var sessionChanges: AsyncStream<Bool> {
        AsyncStream { $0.yield(false) }
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws { throw ServiceError.offline }
    func sendEmailCode(to email: String) async throws {}
    func verifyEmailCode(email: String, code: String) async throws { throw ServiceError.emailCodeDoesNotWork }
    func signOut() async throws {}
}
#endif
