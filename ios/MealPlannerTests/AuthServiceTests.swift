import Testing
import Foundation
import Supabase
@testable import MealPlanner

// The time limit is there so that something that is never reported fails a test instead of hanging the run.
@Suite(.timeLimit(.minutes(1)))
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

    // The app may have gone to signed out by itself, and would wait for ever to hear otherwise.
    @Test func signingInAgainIsReportedEvenWithNoSignOutBetween() async throws {
        let service = AuthService(auth: makeAuth(storage: MemoryAuthStorage()) { sessionResponse(to: $0) })
        var changes = service.sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == false)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")
        #expect(await changes.next() == true)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")
        try await service.signOut()
        // Read as far as the sign-out, so that a missing report fails the test at once.
        var reports: [Bool] = []
        while let signedIn = await changes.next() {
            reports.append(signedIn)
            if !signedIn { break }
        }
        #expect(reports == [true, false])
    }

    @Test func aTokenRefreshIsNotReported() async throws {
        let auth = makeAuth(storage: MemoryAuthStorage()) { sessionResponse(to: $0) }
        let service = AuthService(auth: auth)
        var changes = service.sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == false)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")
        #expect(await changes.next() == true)
        _ = try await auth.refreshSession()
        try await service.signOut()
        #expect(await changes.next() == false)
    }

    @Test func signingOutLeavesOtherDevicesSignedIn() async throws {
        let requests = RequestLog()
        let service = AuthService(auth: makeAuth(storage: MemoryAuthStorage()) { request in
            requests.add(request)
            return sessionResponse(to: request)
        })
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")
        try await service.signOut()

        let logout = try #require(requests.all.last?.url)
        #expect(logout.path().hasSuffix("/logout"))
        #expect(logout.query() == "scope=local")
    }

    // The SDK forgets the session before it tells the server, so the adult is signed out regardless.
    @Test func signingOutOfflineIsNotAnError() async throws {
        let auth = makeAuth(storage: MemoryAuthStorage(), fetch: offlineForLogout)
        let service = AuthService(auth: auth)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")

        try await service.signOut()
        #expect(auth.currentSession == nil)
    }

    @Test func signingOutFailsWhileTheSessionIsStillStored() async throws {
        let storage = MemoryAuthStorage()
        let auth = makeAuth(storage: storage, fetch: offlineForLogout)
        let service = AuthService(auth: auth)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")

        storage.refusesToRemove = true
        await #expect(throws: ServiceError.offline) { try await service.signOut() }
        #expect(auth.currentSession != nil)
    }

    // The server agreed, but the keychain kept the session: the next launch would be signed in.
    @Test func signingOutFailsIfTheSessionStaysAfterASuccessfulLogout() async throws {
        let storage = MemoryAuthStorage()
        let auth = makeAuth(storage: storage) { sessionResponse(to: $0) }
        let service = AuthService(auth: auth)
        try await service.verifyEmailCode(email: "sam@example.com", code: "123456")

        storage.refusesToRemove = true
        await #expect(throws: ServiceError.unexpected("session still stored")) { try await service.signOut() }
        #expect(auth.currentSession != nil)
    }

    @Test(arguments: [
        (403, "otp_expired", ServiceError.emailCodeDoesNotWork),
        (429, "over_email_send_rate_limit", .tooManyRequests),
        (429, "over_request_rate_limit", .tooManyRequests),
    ])
    func emailSignInRefusalsAreToldApart(status: Int, code: String, want: ServiceError) async {
        let service = AuthService(auth: makeAuth(storage: MemoryAuthStorage()) { request in
            // The shape the server answers with for the API version the client asks for.
            let body = #"{"code": "\#(code)", "message": "words that may change"}"#
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                                     headerFields: ["X-Supabase-Api-Version": "2024-01-01"])!)
        })
        await #expect(throws: want) {
            try await service.verifyEmailCode(email: "sam@example.com", code: "123456")
        }
        await #expect(throws: want) { try await service.sendEmailCode(to: "sam@example.com") }
    }

    private func makeAuth(storage: MemoryAuthStorage, fetch: @escaping AuthClient.FetchHandler) -> AuthClient {
        AuthClient(url: URL(string: "https://auth.invalid/auth/v1")!, localStorage: storage, fetch: fetch,
                   autoRefreshToken: false, emitLocalSessionAsInitialSession: true)
    }
}

private func sessionResponse(to request: URLRequest) -> (Data, URLResponse) {
    (expiredSessionJSON, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
}

private let offlineForLogout: AuthClient.FetchHandler = { request in
    if request.url?.path().hasSuffix("/logout") == true { throw URLError(.notConnectedToInternet) }
    return sessionResponse(to: request)
}

private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []

    func add(_ request: URLRequest) { lock.withLock { requests.append(request) } }
    var all: [URLRequest] { lock.withLock { requests } }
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
    /// Stands in for a keychain that won't delete. Set before the call under test.
    var refusesToRemove = false

    func removeAll() { lock.withLock { values = [:] } }
    func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
    func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
    func remove(key: String) throws {
        if refusesToRemove { throw CocoaError(.fileWriteNoPermission) }
        lock.withLock { values[key] = nil }
    }
}
