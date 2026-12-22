#if DEBUG
import Foundation

/// The model for a launch that must never use the network, or nil for an ordinary one.
/// `-signedOut` shows sign-in. `-signedIn none` is an adult with no household, whose one good
/// invite code is K7M2PQ. `-signedIn offline` can't read the household.
/// `-holdCalls` as well holds each sign-in call until the test posts the Darwin notification
/// `uk.familymealplanner.offline.release`, or for five minutes.
@MainActor
func offlineModel(arguments: [String]) -> AppModel? {
    let flag = arguments.firstIndex(of: "-signedIn")
    let scenario = flag.flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    let isSignedOut = arguments.contains("-signedOut")
    // UI tests pass their own arguments, and the gallery needs no backend.
    guard scenario != nil || isSignedOut || arguments.contains("-gallery") else { return nil }
    return AppModel(
        auth: OfflineAuth(isSignedIn: scenario != nil, holdsCalls: arguments.contains("-holdCalls")),
        households: OfflineHouseholds(isOffline: scenario == "offline")
    )
}

/// Stands in for the household service.
actor OfflineHouseholds: HouseholdServicing {
    private let isOffline: Bool
    private var household: HouseholdSummary?
    private let people = [
        MemberSummary(id: UUID(), name: "Sam", age: .a, position: 0),
        MemberSummary(id: UUID(), name: "Alex", age: .a, position: 1),
        MemberSummary(id: UUID(), name: "Mia", age: .c, position: 2),
    ]

    init(isOffline: Bool) {
        self.isOffline = isOffline
    }

    func current() async throws -> HouseholdSummary? {
        if isOffline { throw ServiceError.offline }
        return household
    }

    func create() async throws { household = summary(memberCount: 0) }

    func join(code: String) async throws {
        guard code == "K7M2PQ" else { throw ServiceError.codeDoesNotWork }
        household = summary(memberCount: people.count)
    }

    func invite() async throws -> String { "K7M2PQ" }
    func finishSetup(_ draft: SetupDraft) async throws {}
    func members() async throws -> [MemberSummary] { people }
    func linkMe(to memberID: UUID) async throws {
        household = summary(memberCount: people.count, myMemberID: memberID)
    }
    func leave() async throws { household = nil }

    private func summary(memberCount: Int, myMemberID: UUID? = nil) -> HouseholdSummary {
        HouseholdSummary(id: UUID(), name: "Our family", memberCount: memberCount, myMemberID: myMemberID)
    }
}
#endif
