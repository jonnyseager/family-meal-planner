import Testing
import Foundation
import Supabase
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

    private func signedOutClient() -> SupabaseClient {
        SupabaseClient(
            supabaseURL: URL(string: "https://household.invalid")!,
            supabaseKey: "test-key",
            options: SupabaseClientOptions(auth: .init(storage: MemoryAuthStorage(),
                                                       emitLocalSessionAsInitialSession: true))
        )
    }
}
