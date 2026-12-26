#if DEBUG
import Foundation
import notify

/// The model for a launch that must never use the network, or nil for an ordinary one.
/// `-signedOut` shows sign-in. `-signedIn none` is an adult with no household, whose one good
/// invite code is K7M2PQ. `nonestuck` is too, but signing out fails there as offline.
/// `-signedIn offline` can't read the household.
/// `-signedIn crowd` has just joined one with four adults, one with a long name, and linking
/// always fails as offline. `-signedIn nolist` has just joined one whose people can't be read the
/// first time. `-signedIn reconnects` can't read the household the first time, and then has none.
/// `-signedIn unread` is in no household, joins with that code, and then can't read it the first
/// time. `-signedIn longname` has just joined one whose first adult has a long single name.
/// `-holdCalls` as well holds each sign-in call, sign-out, send of a family and read of its people,
/// each making of a code, each read of it but the first, each count of the adults and each leave, until
/// the test posts the Darwin notification `uk.familymealplanner.offline.release`, or for five minutes.
/// One post lets one go.
///
/// For family setup: `-signedIn setup` is in a household with nobody in it, `setupfails` too but
/// the first send of the family fails as offline, `setupunread` too but the first read after it is
/// saved does, and `setupexists` too but the send finds that there is a family already. The state
/// of the Darwin notification `uk.familymealplanner.offline.sends` is how many times a family has
/// been sent. The people are then the ones that were sent.
///
/// For the way back out of setup: `setup` can be left, and `-holdCalls` holds that up. `setupstuck` is as
/// `setup`, but leaving and signing out fail there as offline. `setupelsewhere` is too, but every read of the
/// household after the first finds that another device has set the family up. `-signedIn none` or `nonestuck`
/// with a `-setupDraft` still has the answers for a household that went by itself.
///
/// For the Family page: `-signedIn family` is in a household of Sam, Alex (vegetarian), Leo (4 to 6,
/// nuts) and Mia (toddler, dairy), and has not said who they are. `familyme` is Sam there, the only
/// adult with an account, and has made no invite. The rest are as `familyme`, but `familytwo` has
/// the invite K7M2PQ and two adults, `familystuck` has those too, and making a new code, leaving and
/// signing out all fail there as offline, `familynine` is the nine below with three allergies for Noah
/// and all seven for Grandad, `familynew` has an allergy for Leo that this version doesn't know,
/// `familyfails` can't read the people the first time, `familylong` has Christopherson for Alex, and
/// `familycodefails` has the invite and two adults, but can't read the invite the first time. `familylinkfails`
/// is as `family`, but saying who they are always fails as offline.
///
/// Offline launches keep their own defaults, emptied at launch unless `-keepsAnswers` is given, so
/// none reads or writes a real draft. `-setupDraft` saves one first: `four` is Sam (me), Alex, Leo
/// (4 to 6, nuts) and Mia (toddler, dairy); `five` adds Ivy (7 to 10); `nine` adds Noah (11 to 14,
/// gluten and sesame), Grandma, Grandad and Rose (toddler); `longname` is Sam (me) and
/// Christopherson.
///
/// `-slowScreens` makes setup as slow as an old phone when a new screen comes up, see `SlowPhone`.
@MainActor
func offlineModel(arguments: [String]) -> AppModel? {
    let flag = arguments.firstIndex(of: "-signedIn")
    let scenario = flag.flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    let isSignedOut = arguments.contains("-signedOut")
    // UI tests pass their own arguments, and the gallery needs no backend.
    guard scenario != nil || isSignedOut || arguments.contains("-gallery") else { return nil }
    SlowPhone.listen(arguments: arguments)
    let suite = "offline"
    guard let defaults = UserDefaults(suiteName: suite) else { fatalError("No offline defaults") }
    if !arguments.contains("-keepsAnswers") { defaults.removePersistentDomain(forName: suite) }
    let draft = arguments.firstIndex(of: "-setupDraft")
        .flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    draft.flatMap(offlineDraft)?.save(to: defaults)
    // One for both, or a call released in one would leave the next in the other released already.
    let hold = arguments.contains("-holdCalls") ? OfflineHold() : nil
    let app = AppModel(
        auth: OfflineAuth(isSignedIn: scenario != nil, canSignOut: !isStuck(scenario), hold: hold),
        households: OfflineHouseholds(scenario: scenario, hold: hold),
        defaults: defaults
    )
    // Or an adult already in a household is taken straight to the tabs.
    if ["crowd", "nolist", "longname"].contains(scenario) { app.joinedThisSession = true }
    return app
}

/// Leaving and signing out, and making a new code, all fail as offline.
private func isStuck(_ scenario: String?) -> Bool {
    ["nonestuck", "setupstuck", "familystuck"].contains(scenario)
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
    private var people: [MemberSummary]
    private var invite: Invite?
    private var hasReadInvite = false
    /// How many adults with an account are in the household.
    private var adults: Int
    /// Whether the call that `nolist`, `reconnects`, `unread`, `setupfails`, `setupunread`, `familyfails` and
    /// `familycodefails` fail once has been tried.
    private var hasFailed = false
    private var hasBeenRead = false
    private let hold: OfflineHold?
    private var sends: UInt64 = 0
    private let sendsToken: Int32

    init(scenario: String?, hold: OfflineHold? = nil) {
        self.scenario = scenario
        var token: Int32 = 0
        notify_register_check("uk.familymealplanner.offline.sends", &token)
        notify_set_state(token, 0)
        sendsToken = token
        self.hold = hold
        people = Self.people(in: scenario)
        let count: Int?
        var me: UUID?
        switch scenario {
        case "setup", "setupfails", "setupunread", "setupexists", "setupstuck", "setupelsewhere":
            count = 0
        case "crowd", "nolist", "longname", "family", "familylinkfails":
            count = people.count
        case "familyme", "familytwo", "familystuck", "familynine", "familynew", "familyfails", "familylong",
             "familycodefails":
            count = people.count
            me = people.first?.id
        default:
            count = nil
        }
        household = count.map { HouseholdSummary(id: UUID(), name: "Our family", memberCount: $0, myMemberID: me) }
        // Whoever has just joined was let in by someone.
        let hasInvite = ["familytwo", "familystuck", "familycodefails"].contains(scenario)
        adults = hasInvite || ["crowd", "nolist", "longname"].contains(scenario) ? 2 : 1
        invite = hasInvite ? Self.invite(code: "K7M2PQ") : nil
    }

    /// Who is in the household, or will be once it has been joined.
    private static func people(in scenario: String?) -> [MemberSummary] {
        let people: [DraftPerson]
        switch scenario {
        case "crowd":
            people = ["Sam", "Alex", "Grandma and Grandad", "Mia"].map { DraftPerson(name: $0) }
        case "longname":
            people = ["Christopher", "Sam"].map { DraftPerson(name: $0) }
        case "family", "familyme", "familytwo", "familystuck", "familynine", "familynew", "familyfails",
             "familylong", "familycodefails", "familylinkfails":
            let draft = offlineDraft(scenario == "familynine" ? "nine" : "four")
            people = (draft?.people ?? []).map {
                var person = $0
                switch person.name {
                case "Alex":
                    person.vegetarian = true
                    if scenario == "familylong" { person.name = "Christopherson" }
                case "Noah": person.allergies.insert(.egg)
                case "Grandad": person.allergies = Set(Allergen.allCases)
                default: break
                }
                return person
            }
        default:
            people = [DraftPerson(name: "Sam"), DraftPerson(name: "Alex"), DraftPerson(name: "Mia", age: .c)]
        }
        return members(people, notRead: scenario == "familynew" ? "Leo" : nil)
    }

    /// As they are once saved. The allergies of whoever is `notRead` are not known.
    private static func members(_ people: [DraftPerson], notRead: String? = nil) -> [MemberSummary] {
        people.enumerated().map { index, person in
            MemberSummary(
                id: person.id, name: person.trimmedName, age: person.age, position: index,
                allergies: person.name == notRead ? nil : Allergen.allCases.filter(person.allergies.contains),
                isVegetarian: person.vegetarian
            )
        }
    }

    /// It lasts a week, as the server's do.
    private static func invite(code: String) -> Invite {
        Invite(code: code, expiresAt: .now + 7 * 24 * 60 * 60)
    }

    func current() async throws -> HouseholdSummary? {
        if scenario == "offline" { throw ServiceError.offline }
        try failFirst(for: "reconnects")
        // Only once there is one, so it is the read after joining that fails.
        if household != nil { try failFirst(for: "unread") }
        if sends > 0 { try failFirst(for: "setupunread") }
        if scenario == "setupelsewhere", hasBeenRead { household = summary(memberCount: people.count) }
        hasBeenRead = true
        return household
    }

    func create() async throws { household = summary(memberCount: 0) }

    func join(code: String) async throws {
        guard code == "K7M2PQ" else { throw ServiceError.codeDoesNotWork }
        household = summary(memberCount: people.count)
        adults = 2
    }

    func currentInvite() async throws -> Invite? {
        // The first is when the sheet opens, and nothing can be done on it until that has answered.
        if hasReadInvite { try await hold?.wait() }
        hasReadInvite = true
        try failFirst(for: "familycodefails")
        return invite
    }
    func makeInvite() async throws -> Invite {
        try await hold?.wait()
        try failIfStuck()
        // A second one can be told from the first.
        let new = Self.invite(code: invite?.code == "K7M2PQ" ? "W4XR8T" : "K7M2PQ")
        invite = new
        return new
    }
    func adultCount() async throws -> Int {
        try await hold?.wait()
        return adults
    }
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
        // As sent, so that the tabs show what was answered.
        people = Self.members(draft.people)
        household = summary(memberCount: people.count, myMemberID: draft.meIndex.map { people[$0].id })
    }
    func members() async throws -> [MemberSummary] {
        try await hold?.wait()
        try failFirst(for: "nolist")
        try failFirst(for: "familyfails")
        return people
    }

    private func failFirst(for failing: String) throws {
        guard scenario == failing, !hasFailed else { return }
        hasFailed = true
        throw ServiceError.offline
    }

    private func failIfStuck() throws {
        if isStuck(scenario) { throw ServiceError.offline }
    }

    func linkMe(to memberID: UUID) async throws {
        if ["crowd", "familylinkfails"].contains(scenario) { throw ServiceError.offline }
        household = summary(memberCount: people.count, myMemberID: memberID)
    }
    func leave() async throws {
        try await hold?.wait()
        try failIfStuck()
        household = nil
        invite = nil
        adults = 1
    }

    /// The one they are in, or a new one.
    private func summary(memberCount: Int, myMemberID: UUID? = nil) -> HouseholdSummary {
        HouseholdSummary(id: household?.id ?? UUID(), name: "Our family", memberCount: memberCount, myMemberID: myMemberID)
    }
}
#endif
