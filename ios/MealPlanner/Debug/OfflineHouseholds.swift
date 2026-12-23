#if DEBUG
import Foundation

/// The model for a launch that must never use the network, or nil for an ordinary one.
/// `-signedOut` shows sign-in. `-signedIn none` is an adult with no household, whose one good
/// invite code is K7M2PQ. `-signedIn offline` can't read the household.
/// `-signedIn crowd` has just joined one with four adults, one with a long name, and linking
/// always fails as offline. `-signedIn nolist` has just joined one whose people can't be read the
/// first time. `-signedIn reconnects` can't read the household the first time, and then has none.
/// `-signedIn unread` is in no household, joins with that code, and then can't read it the first
/// time. `-signedIn longname` has just joined one whose first adult has a long single name.
/// `-holdCalls` as well holds each sign-in call until the test posts the Darwin notification
/// `uk.familymealplanner.offline.release`, or for five minutes.
@MainActor
func offlineModel(arguments: [String]) -> AppModel? {
    let flag = arguments.firstIndex(of: "-signedIn")
    let scenario = flag.flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    let isSignedOut = arguments.contains("-signedOut")
    // UI tests pass their own arguments, and the gallery needs no backend.
    guard scenario != nil || isSignedOut || arguments.contains("-gallery") else { return nil }
    let app = AppModel(
        auth: OfflineAuth(isSignedIn: scenario != nil, holdsCalls: arguments.contains("-holdCalls")),
        households: OfflineHouseholds(scenario: scenario)
    )
    // Or an adult already in a household is taken straight to Ready.
    if ["crowd", "nolist", "longname"].contains(scenario) { app.joinedThisSession = true }
    return app
}

/// Stands in for the household service.
actor OfflineHouseholds: HouseholdServicing {
    private let scenario: String?
    private var household: HouseholdSummary?
    private let people: [MemberSummary]
    /// Whether the read that `nolist`, `reconnects` and `unread` fail once has been tried.
    private var hasFailed = false

    init(scenario: String?) {
        self.scenario = scenario
        let names: [(String, AgeBand)] = scenario == "crowd"
            ? [("Sam", .a), ("Alex", .a), ("Grandma and Grandad", .a), ("Mia", .a)]
            : scenario == "longname" ? [("Christopher", .a), ("Sam", .a)]
            : [("Sam", .a), ("Alex", .a), ("Mia", .c)]
        people = names.enumerated().map { MemberSummary(id: UUID(), name: $1.0, age: $1.1, position: $0) }
        if ["crowd", "nolist", "longname"].contains(scenario) {
            household = HouseholdSummary(id: UUID(), name: "Our family", memberCount: names.count, myMemberID: nil)
        }
    }

    func current() async throws -> HouseholdSummary? {
        if scenario == "offline" { throw ServiceError.offline }
        try failFirst(for: "reconnects")
        // Only once there is one, so it is the read after joining that fails.
        if household != nil { try failFirst(for: "unread") }
        return household
    }

    func create() async throws { household = summary(memberCount: 0) }

    func join(code: String) async throws {
        guard code == "K7M2PQ" else { throw ServiceError.codeDoesNotWork }
        household = summary(memberCount: people.count)
    }

    func invite() async throws -> String { "K7M2PQ" }
    func finishSetup(_ draft: SetupDraft) async throws {}
    func members() async throws -> [MemberSummary] {
        try failFirst(for: "nolist")
        return people
    }

    private func failFirst(for failing: String) throws {
        guard scenario == failing, !hasFailed else { return }
        hasFailed = true
        throw ServiceError.offline
    }

    func linkMe(to memberID: UUID) async throws {
        if scenario == "crowd" { throw ServiceError.offline }
        household = summary(memberCount: people.count, myMemberID: memberID)
    }
    func leave() async throws { household = nil }

    private func summary(memberCount: Int, myMemberID: UUID? = nil) -> HouseholdSummary {
        HouseholdSummary(id: UUID(), name: "Our family", memberCount: memberCount, myMemberID: myMemberID)
    }
}
#endif
