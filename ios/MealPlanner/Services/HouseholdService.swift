import Foundation
import Supabase

struct HouseholdSummary: Decodable, Equatable {
    let id: UUID
    let name: String
    /// Family people, not adults with an account.
    let memberCount: Int
    /// The person in the family who is the signed-in adult, if they have said.
    let myMemberID: UUID?
}

struct MemberSummary: Identifiable, Equatable {
    let id: UUID
    let name: String
    let age: AgeBand
    let position: Int
    /// In `Allergen.allCases` order. Nil when any of them is one this version doesn't know, as the
    /// rest would pass for all of them.
    let allergies: [Allergen]?
    let isVegetarian: Bool
}

extension MemberSummary: Decodable {
    private enum CodingKeys: CodingKey {
        case id, name, age, position, allergies, diet
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        age = try container.decode(AgeBand.self, forKey: .age)
        position = try container.decode(Int.self, forKey: .position)
        // As text: an unknown one read as an `Allergen` would fail the whole family, and the error
        // would quote it.
        let saved = try container.decode([String].self, forKey: .allergies)
        let known = saved.compactMap(Allergen.init)
        allergies = known.count == saved.count ? Allergen.allCases.filter(known.contains) : nil
        isVegetarian = try container.decode(String.self, forKey: .diet) == "veg"
    }
}

/// A code that lets one more adult into the household, until it expires.
struct Invite: Decodable, Equatable, Sendable {
    let code: String
    let expiresAt: Date

    private enum CodingKeys: String, CodingKey {
        case code
        case expiresAt = "expires_at"
    }
}

protocol HouseholdServicing: Sendable {
    /// Nil when the signed-in adult is not in a household.
    func current() async throws -> HouseholdSummary?
    func create() async throws
    func join(code: String) async throws
    /// The invite that works now, whichever adult made it. Nil when there isn't one.
    func currentInvite() async throws -> Invite?
    /// Makes a new invite. The one before it stops working.
    func makeInvite() async throws -> Invite
    /// How many adults with an account are in the household.
    func adultCount() async throws -> Int
    func finishSetup(_ draft: SetupDraft) async throws
    func members() async throws -> [MemberSummary]
    func linkMe(to memberID: UUID) async throws
    func leave() async throws
}

/// The arguments of `finish_setup`. Property names are the JSON keys.
struct FinishSetupParams: Encodable {
    let p_shop: String?
    let p_budget: Int
    let p_together: Together
    let p_members: [MemberRow]
    let p_me: Int?

    init(_ draft: SetupDraft) {
        p_shop = draft.shop
        p_budget = draft.budget ?? draft.suggestedBudget
        p_together = draft.together
        p_members = draft.memberRows()
        p_me = draft.meIndex
    }

    private enum CodingKeys: CodingKey {
        case p_shop, p_budget, p_together, p_members, p_me
    }

    // The function has no defaults, so every key must be sent. The synthesised
    // encoding would drop a nil one.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(p_shop, forKey: .p_shop)
        try container.encode(p_budget, forKey: .p_budget)
        try container.encode(p_together, forKey: .p_together)
        try container.encode(p_members, forKey: .p_members)
        try container.encode(p_me, forKey: .p_me)
    }
}

/// The signed-in adult's own `household_users` row, with their household.
private struct OwnRow: Decodable {
    struct Household: Decodable {
        struct Count: Decodable { let count: Int }
        let id: UUID
        let name: String
        let members: [Count]
    }

    let member_id: UUID?
    let households: Household

    var summary: HouseholdSummary {
        HouseholdSummary(id: households.id, name: households.name,
                         memberCount: households.members.first?.count ?? 0, myMemberID: member_id)
    }
}

final class HouseholdService: HouseholdServicing {
    private let client: SupabaseClient

    init(client: SupabaseClient = supabase) {
        self.client = client
    }

    func current() async throws -> HouseholdSummary? {
        try await signedIn { userID in
            // Row-level security shows every adult's row in the household, so ask for our own.
            let rows: [OwnRow] = try await client.from("household_users")
                .select("member_id, households(id, name, members(count))")
                .eq("user_id", value: userID)
                .execute().value
            return rows.first?.summary
        }
    }

    func create() async throws {
        try await signedIn { _ in
            _ = try await client.rpc("create_household", params: ["p_name": "Our family"]).execute()
        }
    }

    func join(code: String) async throws {
        guard let code = InviteCode.normalise(code) else { throw ServiceError.codeDoesNotWork }
        try await signedIn { _ in
            let household: UUID? = try await client.rpc("join_household", params: ["p_code": code]).execute().value
            if household == nil { throw ServiceError.codeDoesNotWork }
        }
    }

    func currentInvite() async throws -> Invite? {
        try await signedIn { _ in
            let live: [Invite] = try await client.rpc("current_invite").execute().value
            return live.first
        }
    }

    func makeInvite() async throws -> Invite {
        try await signedIn { _ in
            _ = try await client.rpc("create_invite").execute()
        }
        // Making one gives only its code. Reading it back gives the date too, and the one that
        // works if another adult has made one since.
        guard let invite = try await currentInvite() else {
            throw ServiceError.unexpected("no invite after making one")
        }
        return invite
    }

    func adultCount() async throws -> Int {
        try await signedIn { _ in
            // Row-level security shows this household's rows and no others.
            let rows: [[String: UUID]] = try await client.from("household_users")
                .select("user_id")
                .execute().value
            return rows.count
        }
    }

    func finishSetup(_ draft: SetupDraft) async throws {
        try await signedIn { _ in
            _ = try await client.rpc("finish_setup", params: FinishSetupParams(draft)).execute()
        }
    }

    func members() async throws -> [MemberSummary] {
        try await signedIn { _ in
            try await client.from("members")
                .select("id, name, age, position, allergies, diet")
                .order("position", ascending: true)
                .execute().value
        }
    }

    func linkMe(to memberID: UUID) async throws {
        try await signedIn { userID in
            // An update that matches no row succeeds, so ask for the row back.
            let updated: [[String: UUID]] = try await client.from("household_users")
                .update(["member_id": memberID])
                .eq("user_id", value: userID)
                .select("user_id")
                .execute().value
            if updated.isEmpty { throw ServiceError.unexpected("linkMe updated no row") }
        }
    }

    func leave() async throws {
        try await signedIn { _ in
            _ = try await client.rpc("leave_household").execute()
        }
    }

    /// Reads the session before the call. Without one the client would send the request as
    /// anonymous and the refusal would not say why.
    /// A call that fails after the session has gone says so, whatever the server answered.
    private func signedIn<T>(_ body: (UUID) async throws -> T) async throws -> T {
        do {
            return try await serviceCall {
                try await body(try await client.auth.session.user.id)
            }
        } catch let error as ServiceError {
            throw client.auth.currentSession == nil ? .notSignedIn : error
        }
    }
}
