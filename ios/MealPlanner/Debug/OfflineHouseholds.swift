#if DEBUG
import Foundation
import notify

/// The model for a launch that must never use the network, or nil for an ordinary one.
/// `-signedOut` shows sign-in. `-signedIn none` is an adult with no household, whose one good
/// invite code is K7M2PQ. `-signedIn offline` can't read the household.
/// `-signedIn crowd` has just joined one with four adults, one with a long name, and linking
/// always fails as offline. `-signedIn nolist` has just joined one whose people can't be read the
/// first time. `-signedIn reconnects` can't read the household the first time, and then has none.
/// `-signedIn unread` is in no household, joins with that code, and then can't read it the first
/// time. `-signedIn longname` has just joined one whose first adult has a long single name.
/// `-holdCalls` as well holds each sign-in call, and each send of a family, until the test posts
/// the Darwin notification `uk.familymealplanner.offline.release`, or for five minutes.
///
/// For family setup: `-signedIn setup` is in a household with nobody in it, `setupfails` too but
/// the first send of the family fails as offline, `setupunread` too but the first read after it is
/// saved does, `setupexists` too but the send finds that there is a family already, and `family` is
/// in a household with one. The state of the Darwin notification
/// `uk.familymealplanner.offline.sends` is how many times a family has been sent.
///
/// Offline launches keep their own defaults, emptied at launch unless `-keepsAnswers` is given, so
/// none reads or writes a real draft. `-setupDraft` saves one first: `four` is Sam (me), Alex, Leo
/// (4 to 6, nuts) and Mia (toddler, dairy); `five` adds Ivy (7 to 10); `nine` adds Noah (11 to 14,
/// gluten and sesame), Grandma, Grandad and Rose (toddler); `longname` is Sam (me) and
/// Christopherson.
@MainActor
func offlineModel(arguments: [String]) -> AppModel? {
    let flag = arguments.firstIndex(of: "-signedIn")
    let scenario = flag.flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    let isSignedOut = arguments.contains("-signedOut")
    // UI tests pass their own arguments, and the gallery needs no backend.
    guard scenario != nil || isSignedOut || arguments.contains("-gallery") else { return nil }
    let suite = "offline"
    guard let defaults = UserDefaults(suiteName: suite) else { fatalError("No offline defaults") }
    if !arguments.contains("-keepsAnswers") { defaults.removePersistentDomain(forName: suite) }
    let draft = arguments.firstIndex(of: "-setupDraft")
        .flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    draft.flatMap(offlineDraft)?.save(to: defaults)
    let app = AppModel(
        auth: OfflineAuth(isSignedIn: scenario != nil, holdsCalls: arguments.contains("-holdCalls")),
        households: OfflineHouseholds(scenario: scenario, holdsCalls: arguments.contains("-holdCalls")),
        defaults: defaults
    )
    // Or an adult already in a household is taken straight to Ready.
    if ["crowd", "nolist", "longname"].contains(scenario) { app.joinedThisSession = true }
    return app
}

/// The answers `-setupDraft` leaves behind, as if given earlier.
private func offlineDraft(_ name: String) -> SetupDraft? {
    let me = DraftPerson(name: "Sam", isMe: true)
    let four = [
        me,
        DraftPerson(name: "Alex"),
        DraftPerson(name: "Leo", age: .y, allergies: [.nuts]),
        DraftPerson(name: "Mia", age: .t, allergies: [.dairy]),
    ]
    let five = four + [DraftPerson(name: "Ivy", age: .c)]
    switch name {
    case "four": return SetupDraft(people: four)
    case "five": return SetupDraft(people: five)
    case "nine":
        return SetupDraft(people: five + [
            DraftPerson(name: "Noah", age: .o, allergies: [.gluten, .sesame]),
            DraftPerson(name: "Grandma"),
            DraftPerson(name: "Grandad"),
            DraftPerson(name: "Rose", age: .t),
        ])
    case "longname": return SetupDraft(people: [me, DraftPerson(name: "Christopherson")])
    default: return nil
    }
}

/// Stands in for the household service.
actor OfflineHouseholds: HouseholdServicing {
    private let scenario: String?
    private var household: HouseholdSummary?
    private let people: [MemberSummary]
    /// Whether the call that `nolist`, `reconnects`, `unread`, `setupfails` and `setupunread` fail
    /// once has been tried.
    private var hasFailed = false
    private let hold: OfflineHold?
    private var sends: UInt64 = 0
    private let sendsToken: Int32

    init(scenario: String?, holdsCalls: Bool = false) {
        self.scenario = scenario
        var token: Int32 = 0
        notify_register_check("uk.familymealplanner.offline.sends", &token)
        notify_set_state(token, 0)
        sendsToken = token
        hold = holdsCalls ? OfflineHold() : nil
        let names: [(String, AgeBand)] = scenario == "crowd"
            ? [("Sam", .a), ("Alex", .a), ("Grandma and Grandad", .a), ("Mia", .a)]
            : scenario == "longname" ? [("Christopher", .a), ("Sam", .a)]
            : [("Sam", .a), ("Alex", .a), ("Mia", .c)]
        people = names.enumerated().map { MemberSummary(id: UUID(), name: $1.0, age: $1.1, position: $0) }
        let count: Int? = switch scenario {
        case "setup", "setupfails", "setupunread", "setupexists": 0
        case "crowd", "nolist", "longname", "family": names.count
        default: nil
        }
        household = count.map { HouseholdSummary(id: UUID(), name: "Our family", memberCount: $0, myMemberID: nil) }
    }

    func current() async throws -> HouseholdSummary? {
        if scenario == "offline" { throw ServiceError.offline }
        try failFirst(for: "reconnects")
        // Only once there is one, so it is the read after joining that fails.
        if household != nil { try failFirst(for: "unread") }
        if sends > 0 { try failFirst(for: "setupunread") }
        return household
    }

    func create() async throws { household = summary(memberCount: 0) }

    func join(code: String) async throws {
        guard code == "K7M2PQ" else { throw ServiceError.codeDoesNotWork }
        household = summary(memberCount: people.count)
    }

    func invite() async throws -> String { "K7M2PQ" }
    func finishSetup(_ draft: SetupDraft) async throws {
        // Before it is held, so that one still waiting counts too.
        sends += 1
        notify_set_state(sendsToken, sends)
        try await hold?.wait()
        try failFirst(for: "setupfails")
        if scenario == "setupexists" {
            household = summary(memberCount: people.count)
            throw ServiceError.alreadySetUp
        }
        household = summary(memberCount: draft.people.count, myMemberID: draft.meIndex.map { _ in UUID() })
    }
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
