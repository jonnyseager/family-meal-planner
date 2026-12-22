import Testing
import Foundation
import Supabase
import os
@testable import MealPlanner

struct HouseholdServiceTests {
    private func json(_ draft: SetupDraft) throws -> [String: Any] {
        let data = try PostgrestClient.Configuration.jsonEncoder.encode(FinishSetupParams(draft))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // finish_setup has no parameter defaults, so a dropped key means "function not found".
    @Test func unansweredQuestionsAreSentAsNull() throws {
        var draft = SetupDraft(); draft.people = [.init(name: "Sam"), .init(name: "Alex")]
        let params = try json(draft)
        #expect(Set(params.keys) == ["p_shop", "p_budget", "p_together", "p_members", "p_me"])
        #expect(params["p_shop"] is NSNull)
        #expect(params["p_me"] is NSNull)
        #expect(params["p_budget"] as? Int == draft.suggestedBudget)
        #expect(params["p_together"] as? [String: Bool] == ["breakfast": false, "lunch": false, "dinner": true])
        #expect((params["p_members"] as? [[String: Any]])?.map { $0["name"] as? String } == ["Sam", "Alex"])
    }

    @Test func answersAreSent() throws {
        var draft = SetupDraft(); draft.people = [.init(name: "Mia", age: .c), .init(name: "Sam", isMe: true)]
        draft.shop = "Aldi"
        draft.budget = 55
        let params = try json(draft)
        #expect(params["p_shop"] as? String == "Aldi")
        #expect(params["p_budget"] as? Int == 55)
        #expect(params["p_me"] as? Int == 1)
    }

    @Test func aCodeThatCannotBeOneFailsBeforeAnyRequest() async {
        // The host does not resolve, so a request would fail as something else.
        await #expect(throws: ServiceError.codeDoesNotWork) {
            try await HouseholdService(client: signedOutClient()).join(code: "O0I1!!")
        }
    }

    @Test func callsWhileSignedOutSayNotSignedIn() async {
        let service = HouseholdService(client: signedOutClient())
        await #expect(throws: ServiceError.notSignedIn) { try await service.current() }
        await #expect(throws: ServiceError.notSignedIn) { try await service.create() }
        await #expect(throws: ServiceError.notSignedIn) { try await service.join(code: "K7M2PQ") }
    }

    // A sign-out, or a session the server has ended, can land while a request is in flight.
    @Test(arguments: [(true, ServiceError.notSignedIn), (false, .unexpected("42501 refused"))])
    func aFailedCallSaysNotSignedInOnceTheSessionHasGone(sessionLost: Bool, want: ServiceError) async throws {
        let storage = MemoryAuthStorage()
        let host = "household-\(sessionLost).invalid"
        StubServer.handle(host) { request in
            if request.url!.path().hasPrefix("/auth/") { return (200, liveSessionJSON) }
            if sessionLost { storage.removeAll() }
            return (401, #"{"code": "42501", "message": "refused"}"#)
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        let client = SupabaseClient(
            supabaseURL: URL(string: "https://\(host)")!,
            supabaseKey: "test-key",
            options: SupabaseClientOptions(
                auth: .init(storage: storage, autoRefreshToken: false, emitLocalSessionAsInitialSession: true),
                global: .init(session: URLSession(configuration: configuration))
            )
        )
        try await client.auth.verifyOTP(email: "sam@example.com", token: "123456", type: .email)

        await #expect(throws: want) { try await HouseholdService(client: client).members() }
    }

    private func signedOutClient() -> SupabaseClient {
        SupabaseClient(
            supabaseURL: URL(string: "https://household.invalid")!,
            supabaseKey: "test-key",
            options: SupabaseClientOptions(auth: .init(storage: MemoryAuthStorage(),
                                                       emitLocalSessionAsInitialSession: true))
        )
    }
}

private let liveSessionJSON = """
{"access_token": "a", "token_type": "bearer", "expires_in": 3600, "expires_at": 4102444800, "refresh_token": "r",
 "user": {"id": "00000000-0000-0000-0000-000000000001", "aud": "authenticated", "app_metadata": {},
          "user_metadata": {}, "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z"}}
"""

/// Answers a test client's requests without a network, by host name.
private final class StubServer: URLProtocol {
    typealias Handler = @Sendable (URLRequest) -> (status: Int, body: String)
    private static let handlers = OSAllocatedUnfairLock<[String: Handler]>(initialState: [:])

    static func handle(_ host: String, with handler: @escaping Handler) {
        handlers.withLock { $0[host] = handler }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host(),
              let handler = Self.handlers.withLock({ $0[host] }) else { return }
        let (status, body) = handler(request)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
