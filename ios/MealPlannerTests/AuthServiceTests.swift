import Testing
import Foundation
import Supabase
@testable import MealPlanner

struct AuthServiceTests {
    @Test func signedOutIsReportedAtTheStart() async {
        let auth = makeAuth(storage: MemoryAuthStorage()) { _ in throw URLError(.notConnectedToInternet) }
        var changes = AuthService(auth: auth).sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == false)
    }

    // Opening the app offline after the access token has run out must not look like signing out.
    @Test func anExpiredStoredSessionIsStillSignedIn() async throws {
        let storage = MemoryAuthStorage()
        let signingIn = makeAuth(storage: storage) { request in
            (expiredSessionJSON, HTTPURLResponse(url: request.url!, statusCode: 200,
                                                 httpVersion: nil, headerFields: nil)!)
        }
        try await AuthService(auth: signingIn).verifyEmailCode(email: "sam@example.com", code: "123456")

        let relaunched = makeAuth(storage: storage) { _ in throw URLError(.notConnectedToInternet) }
        var changes = AuthService(auth: relaunched).sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == true)
    }

    @Test func signingInAndOutAreReportedOnce() async throws {
        let auth = makeAuth(storage: MemoryAuthStorage()) { request in
            (expiredSessionJSON, HTTPURLResponse(url: request.url!, statusCode: 200,
                                                 httpVersion: nil, headerFields: nil)!)
        }
        let service = AuthService(auth: auth)
        var changes = service.sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == false)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")
        #expect(await changes.next() == true)
        try await service.signOut()
        #expect(await changes.next() == false)
    }

    private func makeAuth(storage: MemoryAuthStorage, fetch: @escaping AuthClient.FetchHandler) -> AuthClient {
        AuthClient(url: URL(string: "https://auth.invalid/auth/v1")!, localStorage: storage, fetch: fetch,
                   autoRefreshToken: false, emitLocalSessionAsInitialSession: true)
    }
}

private let expiredSessionJSON = Data("""
{"access_token": "a", "token_type": "bearer", "expires_in": 3600, "expires_at": 1, "refresh_token": "r",
 "user": {"id": "00000000-0000-0000-0000-000000000001", "aud": "authenticated", "app_metadata": {},
          "user_metadata": {}, "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z"}}
""".utf8)

/// Keeps a test's session out of the keychain, where the app's own session lives.
final class MemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]

    func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
    func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
    func remove(key: String) throws { lock.withLock { values[key] = nil } }
}
