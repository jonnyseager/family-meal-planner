import Testing
import Foundation
import Supabase
import os
@testable import MealPlanner

// The time limit is there so that something that never answers fails a test instead of hanging the run.
@Suite(.timeLimit(.minutes(1)))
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
        let service = try await signedInService(storage: storage) { _ in
            if sessionLost { storage.removeAll() }
            return (401, #"{"code": "42501", "message": "refused"}"#)
        }
        await #expect(throws: want) { try await service.members() }
    }

    // MARK: The people

    /// One person, as the service reads them from what the members table holds.
    private func member(allergies: String = "[]", diet: String = "all") async throws -> MemberSummary {
        let service = try await signedInService { request in
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            // The server sends only what is asked for.
            guard query.first(where: { $0.name == "select" })?.value == "id,name,age,position,allergies,diet" else {
                return (400, #"{"message": "asked for something else"}"#)
            }
            return (200, """
                [{"id": "00000000-0000-0000-0000-000000000002", "name": "Leo", "age": "y", "position": 2,
                  "allergies": \(allergies), "diet": "\(diet)"}]
                """)
        }
        return try #require(try await service.members().first)
    }

    @Test func allergiesAreReadInOrder() async throws {
        let leo = try await member(allergies: #"["nuts", "dairy"]"#)
        #expect(leo.allergies == [.dairy, .nuts])
        #expect(leo.name == "Leo")
        #expect(leo.age == .y)
        #expect(leo.position == 2)
    }

    @Test func noAllergiesIsAnEmptyList() async throws {
        let leo = try await member(allergies: "[]")
        #expect(leo.allergies == [])
    }

    // Saved by a newer version. The ones this one knows would pass for all of them.
    @Test(arguments: [#"["nuts", "mustard"]"#, #"["mustard"]"#])
    func anUnknownAllergyMakesThemAllUnread(saved: String) async throws {
        let leo = try await member(allergies: saved)
        #expect(leo.allergies == nil)
    }

    @Test(arguments: [("veg", true), ("all", false)])
    func vegetarianIsRead(diet: String, want: Bool) async throws {
        #expect(try await member(diet: diet).isVegetarian == want)
    }

    // MARK: Invites and adults

    /// Answers by the last part of the address, and refuses anything else.
    private func service(answering answers: [String: String]) async throws -> HouseholdService {
        try await signedInService { request in
            answers[request.url!.lastPathComponent].map { (200, $0) } ?? (404, #"{"message": "not found"}"#)
        }
    }

    // `create_invite` gives only the code.
    @Test func makingAnInviteReadsItsDate() async throws {
        let service = try await service(answering: [
            "create_invite": #""K7M2PQ""#,
            "current_invite": #"[{"code": "K7M2PQ", "expires_at": "2026-12-31T10:15:30.123456+00:00"}]"#,
        ])
        let invite = try await service.makeInvite()
        #expect(invite.code == "K7M2PQ")
        let want = try Date("2026-12-31T10:15:30Z", strategy: .iso8601)
        #expect(abs(invite.expiresAt.timeIntervalSince(want)) < 1)
        #expect(try await service.currentInvite() == invite)
    }

    @Test func noInviteThatWorksIsNil() async throws {
        // Making one is refused here, so reading is seen not to.
        let service = try await service(answering: ["current_invite": "[]"])
        #expect(try await service.currentInvite() == nil)
        await #expect(throws: ServiceError.self) { try await service.makeInvite() }
    }

    @Test func theAdultsAreCounted() async throws {
        let service = try await service(answering: ["household_users": """
            [{"user_id": "00000000-0000-0000-0000-000000000001"}, {"user_id": "00000000-0000-0000-0000-000000000003"}]
            """])
        #expect(try await service.adultCount() == 2)
    }

    // MARK: Clients

    /// A service whose adult is signed in, with a server that answers as given.
    private func signedInService(
        storage: MemoryAuthStorage = MemoryAuthStorage(), answer: @escaping StubServer.Handler
    ) async throws -> HouseholdService {
        let host = "household-\(UUID().uuidString.lowercased()).invalid"
        StubServer.handle(host) { request in
            request.url!.path().hasPrefix("/auth/") ? (200, liveSessionJSON) : answer(request)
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
        return HouseholdService(client: client)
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
