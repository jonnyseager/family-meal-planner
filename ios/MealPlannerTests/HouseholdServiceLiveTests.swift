import Testing
import Foundation
import Supabase
@testable import MealPlanner

extension Tag {
    @Tag static var live: Self
}

private let environment = ProcessInfo.processInfo.environment

/// Runs against the ios-dev branch with two throwaway users. Password sign-in exists only here.
@Suite(.tags(.live), .enabled(if: environment["LIVE_TESTS"] == "1"))
struct HouseholdServiceLiveTests {
    private static let devBranch = "pampszandpdnxmcklwul"

    @Test(.timeLimit(.minutes(3)))
    func twoAdultsShareAHousehold() async throws {
        // Never write anywhere but ios-dev.
        try #require(AppConfig.supabaseURL.host()?.contains(Self.devBranch) == true)

        let clientA = try await signedIn(as: "LIVE_EMAIL_A")
        let clientB = try await signedIn(as: "LIVE_EMAIL_B")
        let a = HouseholdService(client: clientA)
        let b = HouseholdService(client: clientB)

        try await leaveAnyHousehold(a, b)
        do {
            try await run(a, b)
        } catch {
            try? await leaveAnyHousehold(a, b)
            throw error
        }
        try await leaveAnyHousehold(a, b)

        try await AuthService(auth: clientB.auth).signOut()
        await #expect(throws: ServiceError.notSignedIn) { try await b.current() }
        try await AuthService(auth: clientA.auth).signOut()

        // The server's answer to a wrong email code is read as such. No email is sent.
        let emailB = try #require(environment["LIVE_EMAIL_B"])
        await #expect(throws: ServiceError.emailCodeDoesNotWork) {
            try await AuthService(auth: clientB.auth).verifyEmailCode(email: emailB, code: "000000")
        }
    }

    private func run(_ a: HouseholdService, _ b: HouseholdService) async throws {
        try await a.create()
        let new = try #require(try await a.current())
        #expect(new.name == "Our family")
        #expect(new.memberCount == 0)
        #expect(new.myMemberID == nil)
        await #expect(throws: ServiceError.alreadyInHousehold) { try await a.create() }

        var draft = SetupDraft()
        draft.people = [
            .init(name: "Sam", allergies: [.nuts], isMe: true),
            .init(name: "Alex", vegetarian: true),
        ]
        try await a.finishSetup(draft)
        let members = try await a.members()
        #expect(members.map(\.name) == ["Sam", "Alex"])
        #expect(members.map(\.position) == [0, 1])
        #expect(members.map(\.age) == [.a, .a])
        let sam = try #require(members.first)
        let alex = try #require(members.last)
        let setUp = try #require(try await a.current())
        #expect(setUp.id == new.id)
        #expect(setUp.memberCount == 2)
        #expect(setUp.myMemberID == sam.id)
        await #expect(throws: ServiceError.alreadySetUp) { try await a.finishSetup(draft) }

        let code = try await a.makeInvite().code
        let codeIsWellFormed = InviteCode.normalise(code) == code
        #expect(codeIsWellFormed)
        await #expect(throws: ServiceError.alreadyInHousehold) { try await a.join(code: "AAAAAA") }

        #expect(try await b.current() == nil)
        // The server answers null for a code it doesn't know. Counts towards 10 bad codes an hour.
        let unknown = code == "ZZZZZZ" ? "YYYYYY" : "ZZZZZZ"
        await #expect(throws: ServiceError.codeDoesNotWork) { try await b.join(code: unknown) }
        try await b.join(code: " \(code.lowercased()) ")
        let joined = try #require(try await b.current())
        #expect(joined.id == new.id)
        #expect(joined.memberCount == 2)
        #expect(joined.myMemberID == nil)

        try await b.linkMe(to: alex.id)
        #expect(try await b.current()?.myMemberID == alex.id)
        #expect(try await a.current() == setUp)

        try await b.leave()
        try await a.leave()
        #expect(try await a.current() == nil)
        #expect(try await b.current() == nil)
        // No row of B's own to update: PostgREST reports success, the service must not.
        await #expect(throws: ServiceError.self) { try await b.linkMe(to: alex.id) }
    }

    private func leaveAnyHousehold(_ services: HouseholdService...) async throws {
        for service in services where try await service.current() != nil {
            try await service.leave()
        }
    }

    private func signedIn(as emailKey: String) async throws -> SupabaseClient {
        let email = try #require(environment[emailKey])
        let password = try #require(environment["LIVE_PASSWORD"])
        let client = SupabaseClient(
            supabaseURL: AppConfig.supabaseURL,
            supabaseKey: AppConfig.supabaseKey,
            options: SupabaseClientOptions(auth: .init(storage: MemoryAuthStorage(),
                                                       emitLocalSessionAsInitialSession: true))
        )
        try await client.auth.signIn(email: email, password: password)
        return client
    }
}
