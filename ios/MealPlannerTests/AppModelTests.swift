import Foundation
import os
import Testing
@testable import MealPlanner

// The time limit is there so that something that never answers fails a test instead of hanging the run.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct AppModelTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "AppModelTests-\(UUID())"
    private let defaults: UserDefaults
    private let app: AppModel
    private let link = URL(string: "mealplanner://join/k7m2pq")!

    init() {
        defaults = UserDefaults(suiteName: suite)!
        app = AppModel(auth: auth, households: households, defaults: defaults)
    }

    /// Waits for what another task does. Bounded, so a model that never does it fails the test.
    private func eventually(_ condition: () async -> Bool) async {
        for _ in 0..<2000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out")
    }

    /// Lets anything already started finish, before saying that nothing happened.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(30))
    }

    private func start(signedIn: Bool) {
        let app = app
        Task { await app.start() }
        auth.send(signedIn)
    }

    /// Starts signed in and waits for the first answer.
    private func startSignedIn(_ household: HouseholdSummary?, phase: AppPhase) async {
        await households.set(household: household)
        start(signedIn: true)
        await eventually { app.phase == phase }
    }

    // MARK: Phases

    @Test func nothingIsKnownAtFirst() {
        #expect(app.phase == .loading)
    }

    @Test func signedOutNeedsNoHousehold() async {
        start(signedIn: false)
        await eventually { app.phase == .signedOut }
        #expect(await households.calls.isEmpty)
    }

    @Test func aHouseholdWithNoPeopleReopensSetupAndCreatesNothing() async {
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        #expect(app.phase == .setup)
        #expect(await households.calls == [.current])
    }

    @Test func aRepeatedSignedInKeepsThePhase() async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        await households.hold()
        auth.send(true)
        await eventually { await households.heldCurrent == 1 }
        #expect(app.phase == .ready)
        await households.resolveCurrent(0, with: .success(summary(memberCount: 0)))
        await eventually { app.phase == .setup }
    }

    @Test func signingInLoadsBeforeShowingAnything() async {
        start(signedIn: false)
        await eventually { app.phase == .signedOut }
        await households.hold()
        auth.send(true)
        await eventually { await households.heldCurrent == 1 }
        #expect(app.phase == .loading)
        await households.resolveCurrent(0, with: .success(nil))
        await eventually { app.phase == .needsHousehold }
    }

    /// The answer that counts is the newest one's, so whoever asked first waits for that too.
    @Test func aRefreshEndsWithTheNewestOne() async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        await households.hold()
        let app = app
        let first = Task { await app.refresh() }
        await eventually { await households.heldCurrent == 1 }
        let second = Task { await app.refresh() }
        await eventually { await households.heldCurrent == 2 }
        var firstIsBack = false
        let watch = Task {
            _ = await first.value
            firstIsBack = true
        }
        await households.resolveCurrent(0, with: .success(nil))
        await settle()
        #expect(!firstIsBack)
        #expect(app.phase == .ready)
        let newest = summary(memberCount: 2)
        await households.resolveCurrent(1, with: .success(newest))
        await watch.value
        #expect(await first.value)
        #expect(await second.value)
        #expect(app.householdID == newest.id)
    }

    @Test func aRefreshSaysWhetherItWorked() async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        #expect(await app.refresh())
        await households.fail(current: ServiceError.offline)
        #expect(await app.refresh() == false)
    }

    // MARK: When the household can't be read

    @Test func aFailedFirstLoadStaysLoadingAndSaysWhy() async {
        await households.fail(current: ServiceError.offline)
        start(signedIn: true)
        await eventually { app.loadError != nil }
        #expect(app.phase == .loading)
        #expect(app.loadError == ServiceError.offline.message)
        #expect(!app.isRefreshing)

        await households.fail(current: nil)
        await app.refresh()
        #expect(app.phase == .needsHousehold)
        #expect(app.loadError == nil)
    }

    @Test func aFailedRefreshKeepsThePhase() async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        await households.fail(current: ServiceError.offline)
        await app.refresh()
        #expect(app.phase == .ready)
    }

    @Test func notSignedInGoesToSignedOut() async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        await households.fail(current: ServiceError.notSignedIn)
        await app.refresh()
        #expect(app.phase == .signedOut)
        #expect(app.loadError == nil)
    }

    @Test func aCancelledRefreshSaysNothing() async {
        await households.fail(current: CancellationError())
        start(signedIn: true)
        await eventually { await households.calls == [.current] }
        await settle()
        #expect(app.phase == .loading)
        #expect(app.loadError == nil)
    }

    @Test func anOlderAnswerDoesNotOverwriteANewerOne() async {
        await households.hold()
        start(signedIn: true)
        await eventually { await households.heldCurrent == 1 }
        auth.send(true)
        await eventually { await households.heldCurrent == 2 }
        await households.resolveCurrent(1, with: .success(summary(memberCount: 3)))
        await eventually { app.phase == .ready }
        await households.resolveCurrent(0, with: .success(nil))
        await settle()
        #expect(app.phase == .ready)
    }

    @Test(arguments: [false, true])
    func anAnswerAfterSigningOutChangesNothing(fails: Bool) async {
        await households.hold()
        start(signedIn: true)
        await eventually { await households.heldCurrent == 1 }
        auth.send(false)
        await eventually { app.phase == .signedOut }
        await households.resolveCurrent(0, with: fails ? .failure(ServiceError.offline) : .success(summary(memberCount: 3)))
        await settle()
        #expect(app.phase == .signedOut)
        #expect(app.householdID == nil)
        #expect(app.loadError == nil)
    }

    // MARK: Signing out

    @Test func signingOutForgetsEverything() async {
        await startSignedIn(nil, phase: .needsHousehold)
        SetupDraft(people: [.init(name: "Sam")]).save(to: defaults)
        app.joinedThisSession = true
        app.handle(url: link)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(SetupDraft.load(from: defaults) == nil)
        #expect(!app.joinedThisSession)
        #expect(app.pendingInviteCode == nil)
    }

    @Test func launchingSignedOutKeepsTheLinkThatOpenedTheApp() async {
        app.handle(url: link)
        start(signedIn: false)
        await eventually { app.phase == .signedOut }
        #expect(app.pendingInviteCode == "K7M2PQ")

        await households.set(household: nil)
        auth.send(true)
        await eventually { app.phase == .needsHousehold }
        #expect(app.pendingInviteCode == "K7M2PQ")
        #expect(!app.showsAlreadyInHousehold)
    }

    // Such as a session that ended while the app was closed.
    @Test func launchingSignedOutForgetsTheSetupDraft() async {
        SetupDraft(people: [.init(name: "Sam")]).save(to: defaults)
        app.handle(url: link)
        start(signedIn: false)
        await eventually { app.phase == .signedOut }
        #expect(SetupDraft.load(from: defaults) == nil)
        #expect(app.pendingInviteCode == "K7M2PQ")
    }

    @Test func launchingSignedInKeepsTheSetupDraft() async {
        SetupDraft(people: [.init(name: "Sam")]).save(to: defaults)
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        #expect(SetupDraft.load(from: defaults) != nil)
    }

    @Test func aLateAnswerForOneAccountDoesNotReachTheNext() async {
        await households.hold()
        start(signedIn: true)
        await eventually { await households.heldCurrent == 1 }
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await eventually { await households.heldCurrent == 2 }
        // The second account's household has nobody in it yet; the first's has a family.
        await households.resolveCurrent(1, with: .success(summary(memberCount: 0)))
        await eventually { app.phase == .setup }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 3)))
        await settle()
        #expect(app.phase == .setup)
    }

    // MARK: Signing out by choice

    enum FirstToArrive: CaseIterable { case sessionChange, returnOfTheCall }

    /// Makes the sign-out end the session before it returns, as the real one nearly always does,
    /// and then wait until the app has `phase`.
    private func signOutEndsTheSession(signingBackIn: Bool = false, thenFails: Bool = false) {
        let (app, auth) = (app, auth)
        auth.onSignOut { @MainActor in
            auth.send(false)
            for _ in 0..<2000 where app.phase != .signedOut { try await Task.sleep(for: .milliseconds(1)) }
            if signingBackIn {
                auth.send(true)
                for _ in 0..<2000 where app.phase != .setup { try await Task.sleep(for: .milliseconds(1)) }
            }
            if thenFails { throw ServiceError.offline }
        }
    }

    @Test(arguments: FirstToArrive.allCases)
    func signingOutByChoiceOwesNoNotice(first: FirstToArrive) async throws {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        if first == .sessionChange { signOutEndsTheSession() }
        try await app.signOutByChoice()
        #expect(app.phase == .signedOut)
        if first == .returnOfTheCall {
            auth.send(false)
            await settle()
        }
        #expect(app.phase == .signedOut)
        #expect(!SetupDraft.isSaved(in: defaults))
        #expect(app.setupNotice == nil)
        #expect(relaunched().setupNotice == nil)
    }

    @Test func signingOutByChoiceDropsANoticeNotYetRead() async throws {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        #expect(app.setupNotice == .alreadySetUp)
        try await app.signOutByChoice()
        #expect(app.setupNotice == nil)
    }

    @Test func aFailedSignOutStaysSignedInAndCanStillOweANotice() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        auth.onSignOut { throw ServiceError.offline }
        await #expect(throws: ServiceError.offline) { try await app.signOutByChoice() }
        #expect(app.phase == .setup)
        #expect(SetupDraft.isSaved(in: defaults))

        // Later, by itself.
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == .signedOut)
    }

    /// Telling the server failed, long after the session had ended. There is nobody it is any use to.
    @Test(arguments: [false, true])
    func aSignOutThatFailsAfterItHasWorkedIsNoFailure(signingBackIn: Bool) async {
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        signOutEndsTheSession(signingBackIn: signingBackIn, thenFails: true)
        await #expect(throws: Never.self) { try await app.signOutByChoice() }
        #expect(app.phase == (signingBackIn ? .setup : .signedOut))
    }

    /// The old sign-out ends while the next session is waiting for one of its own.
    @Test func aLateSignOutKeepsTheChoiceOfTheNextSession() async throws {
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        let (app, auth) = (app, auth)
        let (first, second) = (Gate(), Gate())
        auth.onSignOut {
            auth.send(false)
            try await first.wait()
        }
        let old = Task { try await app.signOutByChoice() }
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await eventually { app.phase == .setup }
        leftOverDraft()
        auth.onSignOut { try await second.wait() }
        let new = Task { try await app.signOutByChoice() }
        await settle()
        first.open()
        try await old.value
        // It ends by the session change, with the call still out. They asked for it, so nothing is owed.
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == nil)
        #expect(!SetupDraft.isSaved(in: defaults))
        second.open()
        try await new.value
    }

    // The session ends at once, but telling the server can take a minute with no connection.
    @Test func signingBackInBeforeTheSignOutReturnsIsKept() async throws {
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        signOutEndsTheSession(signingBackIn: true)
        try await app.signOutByChoice()
        #expect(app.phase == .setup)
    }

    // MARK: Leaving

    @Test func leavingGoesBackToTheStart() async throws {
        let me = UUID()
        app.joinedThisSession = true
        await startSignedIn(summary(memberCount: 3, myMemberID: me), phase: .ready)
        #expect(app.myMemberID == me)
        try await app.leaveHousehold()
        #expect(app.phase == .needsHousehold)
        #expect(app.myMemberID == nil)
        #expect(!app.joinedThisSession)
        #expect(await households.calls == [.current, .leave])
    }

    /// From setup part way through, and with a notice not yet read.
    @Test(arguments: [0, 3])
    func leavingClearsTheAnswersAndOwesNoNotice(memberCount: Int) async throws {
        leftOverDraft()
        await startSignedIn(summary(memberCount: memberCount), phase: memberCount == 0 ? .setup : .ready)
        #expect(app.setupNotice == (memberCount == 0 ? nil : .alreadySetUp))
        try await app.leaveHousehold()
        #expect(app.phase == .needsHousehold)
        #expect(!SetupDraft.isSaved(in: defaults))
        #expect(app.setupNotice == nil)
        #expect(relaunched().setupNotice == nil)
    }

    @Test func aFailedLeaveChangesNothing() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        await households.fail(action: ServiceError.offline)
        await #expect(throws: ServiceError.offline) { try await app.leaveHousehold() }
        #expect(app.phase == .setup)
        #expect(SetupDraft.load(from: defaults)?.people.map(\.allergies) == [[.nuts]])
        #expect(app.setupNotice == nil)
    }

    @Test func aReadBegunBeforeLeavingIsIgnored() async throws {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        await households.hold()
        let app = app
        let read = Task { await app.refresh() }
        await eventually { await households.heldCurrent == 1 }
        let leave = Task { try await app.leaveHousehold() }
        await eventually { await households.calls.last == .leave }
        await households.release()
        try await leave.value
        #expect(app.phase == .needsHousehold)
        await households.resolveCurrent(0, with: .success(summary(memberCount: 3)))
        _ = await read.value
        #expect(app.phase == .needsHousehold)
    }

    @Test func aLeaveThatEndsAfterSigningOutLeavesNoMark() async throws {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        await households.hold()
        let app = app
        let leave = Task { try await app.leaveHousehold() }
        await eventually { await households.calls.last == .leave }
        auth.send(false)
        await eventually { app.phase == .signedOut }
        await households.release()
        try await leave.value
        #expect(app.setupNotice == .signedOut)

        // The next account's household is read before anything is shown.
        auth.send(true)
        await eventually { await households.heldCurrent == 1 }
        #expect(app.phase == .loading)
        await households.resolveCurrent(0, with: .success(nil))
        await eventually { app.phase == .needsHousehold }
    }

    // MARK: Leaving on a slow connection

    private func timesAskedToLeave() async -> Int {
        await households.calls.count(where: { $0 == .leave })
    }

    /// Asks to leave, and waits until the server has been asked. From here on nothing is answered
    /// until the test does.
    private func beginLeaving() async -> Task<Void, any Error> {
        let before = await timesAskedToLeave()
        await households.hold()
        let app = app
        let leave = Task { try await app.leaveHousehold() }
        await eventually { await timesAskedToLeave() == before + 1 }
        return leave
    }

    /// Reads the household while everything is held, and gives this answer.
    private func read(_ answer: HouseholdSummary?) async {
        let index = await households.heldCurrent
        let app = app
        let read = Task { await app.refresh() }
        await eventually { await households.heldCurrent == index + 1 }
        await households.resolveCurrent(index, with: .success(answer))
        _ = await read.value
    }

    @Test(arguments: [false, true])
    func aSecondLeaveSendsNothingAndEndsAsTheFirstDoes(fails: Bool) async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        if fails { await households.fail(action: ServiceError.offline) }
        let app = app
        let first = await beginLeaving()
        let second = Task { try await app.leaveHousehold() }
        await settle()
        #expect(await timesAskedToLeave() == 1)
        await households.release()
        for leave in [first, second] {
            if fails {
                await #expect(throws: ServiceError.offline) { try await leave.value }
            } else {
                await #expect(throws: Never.self) { try await leave.value }
            }
        }
        #expect(app.phase == (fails ? .ready : .needsHousehold))
    }

    @Test func aLeaveThatFailedCanBeTriedAgain() async throws {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        await households.fail(action: ServiceError.offline)
        await #expect(throws: ServiceError.offline) { try await app.leaveHousehold() }
        await households.fail(action: nil)
        try await app.leaveHousehold()
        #expect(await timesAskedToLeave() == 2)
        #expect(app.phase == .needsHousehold)
    }

    /// Asked twice, the first reply comes, and answers are begun in a new household.
    @Test func aSecondLeaveDoesNotReachTheNextHousehold() async throws {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        let app = app
        let first = await beginLeaving()
        let second = Task { try await app.leaveHousehold() }
        await settle()
        await households.releaseFirst()
        try await first.value
        #expect(app.phase == .needsHousehold)
        await read(summary(memberCount: 0))
        #expect(app.phase == .setup)
        leftOverDraft()
        await households.release()
        try await second.value
        #expect(app.phase == .setup)
        #expect(SetupDraft.isSaved(in: defaults))
        #expect(await timesAskedToLeave() == 1)
    }

    /// Asked once. A read shows that they are out before the reply comes, and they start again.
    @Test func aLateLeaveKeepsTheNextHouseholdAndItsAnswers() async throws {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        let leave = await beginLeaving()
        await read(nil)
        #expect(app.phase == .needsHousehold)
        await read(summary(memberCount: 0))
        #expect(app.phase == .setup)
        leftOverDraft()
        await households.release()
        try await leave.value
        #expect(app.phase == .setup)
        #expect(SetupDraft.isSaved(in: defaults))
    }

    /// As above, but they have joined the next one and its first read is still on its way.
    @Test func aLateLeaveDoesNotDropTheReadOfTheNextHousehold() async throws {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        let leave = await beginLeaving()
        await read(nil)
        app.joinedThisSession = true
        let app = app
        let read = Task { await app.refresh() }
        await eventually { await households.heldCurrent == 2 }
        await households.release()
        try await leave.value
        #expect(app.phase == .needsHousehold)
        await households.resolveCurrent(1, with: .success(summary(memberCount: 2)))
        _ = await read.value
        #expect(app.phase == .pickMe)
    }

    /// From setup part way through, and with a notice not yet read.
    @Test(arguments: [0, 3])
    func aLeaveSeenFirstByAReadStillClearsTheAnswers(memberCount: Int) async throws {
        leftOverDraft()
        await startSignedIn(summary(memberCount: memberCount), phase: memberCount == 0 ? .setup : .ready)
        let leave = await beginLeaving()
        await read(nil)
        #expect(app.phase == .needsHousehold)
        await households.release()
        try await leave.value
        #expect(app.phase == .needsHousehold)
        #expect(!SetupDraft.isSaved(in: defaults))
        #expect(app.setupNotice == nil)
    }

    // MARK: Leaving, when the reply is late or lost

    /// Asks to leave from setup with an allergy given, and no reply comes: only that they are offline.
    private func leaveWithNoReply() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        await households.fail(.leave, with: ServiceError.offline)
        await #expect(throws: ServiceError.offline) { try await app.leaveHousehold() }
        #expect(SetupDraft.isSaved(in: defaults))
    }

    /// The server did it before the reply was lost, so the answers are as unwanted as if it had come.
    /// By now they may even have started again on another device.
    @Test(arguments: [false, true])
    func aLeaveWithNoReplyClearsTheAnswersOnceTheyAreSeenToBeOut(isInAnother: Bool) async {
        await leaveWithNoReply()
        await households.set(household: isInAnother ? summary(memberCount: 0) : nil)
        await app.refresh()
        #expect(app.phase == (isInAnother ? .setup : .needsHousehold))
        #expect(!SetupDraft.isSaved(in: defaults))
        #expect(app.setupNotice == nil)
        #expect(relaunched().setupNotice == nil)
    }

    /// It never got there. Nothing is cleared, and that leave is over: if the household goes later on by
    /// itself, the answers given in it are kept as they always are.
    @Test func aLeaveWithNoReplyThatDidNothingClearsNothing() async {
        await leaveWithNoReply()
        await app.refresh()
        #expect(app.phase == .setup)
        #expect(SetupDraft.load(from: defaults)?.people.map(\.allergies) == [[.nuts]])

        await households.set(household: nil)
        await app.refresh()
        #expect(app.phase == .needsHousehold)
        #expect(SetupDraft.load(from: defaults)?.people.map(\.allergies) == [[.nuts]])
    }

    /// The first read after it failed too, so whether they are out was not known until much later.
    @Test func aLeaveWithNoReplyIsRememberedUntilItIsKnown() async {
        await leaveWithNoReply()
        await households.fail(current: ServiceError.offline)
        await app.refresh()
        #expect(app.phase == .setup)
        #expect(SetupDraft.isSaved(in: defaults))
        await households.fail(current: nil)
        await households.set(household: nil)
        await app.refresh()
        #expect(app.phase == .needsHousehold)
        #expect(!SetupDraft.isSaved(in: defaults))
    }

    /// The answers go with the read, and not only when the reply comes, which may be a minute later or
    /// never. By then there may be new ones, begun in the next household, and those stay.
    @Test(arguments: [false, true])
    func aReadThatShowsThemOutClearsTheAnswersBeforeTheReply(replyIsLost: Bool) async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        if replyIsLost { await households.fail(.leave, with: ServiceError.offline) }
        let leave = await beginLeaving()
        await read(nil)
        #expect(app.phase == .needsHousehold)
        #expect(!SetupDraft.isSaved(in: defaults))
        #expect(app.setupNotice == nil)

        await read(summary(memberCount: 0))
        #expect(app.phase == .setup)
        leftOverDraft()
        await households.release()
        _ = try? await leave.value
        #expect(app.phase == .setup)
        #expect(SetupDraft.isSaved(in: defaults))
        await read(nil)
        #expect(SetupDraft.isSaved(in: defaults), "The old leave cleared the answers of the next household")
    }

    /// A read that was already out can say that they are still in, while the leave is on its way.
    @Test func aReadThatShowsThemStillInDoesNotEndALeaveThatIsOut() async {
        leftOverDraft()
        let household = summary(memberCount: 0)
        await startSignedIn(household, phase: .setup)
        let leave = await beginLeaving()
        await read(household)
        #expect(SetupDraft.isSaved(in: defaults))
        await read(nil)
        #expect(app.phase == .needsHousehold)
        #expect(!SetupDraft.isSaved(in: defaults))
        await households.release()
        _ = try? await leave.value
    }

    /// Whether the last adult got out is nothing to the next one, who is in another household and is still
    /// owed the news that answers were cleared.
    @Test func aLeaveWithNoReplyIsForgottenAtTheNextSignIn() async {
        await leaveWithNoReply()
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == .signedOut)
        await households.set(household: summary(memberCount: 0))
        auth.send(true)
        await eventually { app.phase == .setup }
        #expect(app.setupNotice == .signedOut)
    }

    /// Nobody asked to leave from here.
    @Test func aHouseholdThatGoesByItselfKeepsTheAnswers() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        await households.set(household: nil)
        await app.refresh()
        #expect(app.phase == .needsHousehold)
        #expect(SetupDraft.isSaved(in: defaults))
    }

    /// Read before the server acted on the leave, the household they were in would stay on screen.
    @Test func aLeaveThatEndsAfterSigningBackInReadsTheHouseholdAgain() async throws {
        let household = summary(memberCount: 3)
        await startSignedIn(household, phase: .ready)
        let leave = await beginLeaving()
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(household))
        await eventually { app.phase == .ready }
        await households.release()
        await eventually { await households.heldCurrent == 2 }
        await households.resolveCurrent(1, with: .success(nil))
        try await leave.value
        #expect(app.phase == .needsHousehold)
    }

    /// One at a time is for each session. The old one neither holds up the new one nor ends its turn.
    @Test func someoneElseCanLeaveWhileAnOldLeaveIsStillWaiting() async throws {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        let app = app
        let old = await beginLeaving()
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await eventually { await households.heldCurrent == 1 }
        let theirs = summary(memberCount: 2)
        await households.resolveCurrent(0, with: .success(theirs))
        await eventually { app.phase == .ready }
        let new = await beginLeaving()

        await households.releaseFirst()
        await eventually { await households.heldCurrent == 2 }
        await households.resolveCurrent(1, with: .success(theirs))
        try await old.value
        #expect(app.phase == .ready)
        let again = Task { try await app.leaveHousehold() }
        await settle()
        #expect(await timesAskedToLeave() == 2)

        await households.release()
        try await new.value
        try await again.value
        #expect(app.phase == .needsHousehold)
    }

    /// No reply came, and they were told that they are in a household when they opened a link. They were out
    /// of it all along.
    @Test func beingOutTakesBackThatTheyAreInAHousehold() async {
        await leaveWithNoReply()
        app.handle(url: link)
        #expect(app.showsAlreadyInHousehold)
        await households.set(household: nil)
        await app.refresh()
        #expect(app.phase == .needsHousehold)
        #expect(!app.showsAlreadyInHousehold)
    }

    // MARK: Invite links

    @Test func aLinkWithNoHouseholdKeepsTheCode() async {
        await startSignedIn(nil, phase: .needsHousehold)
        app.handle(url: link)
        #expect(app.pendingInviteCode == "K7M2PQ")
        #expect(!app.showsAlreadyInHousehold)
    }

    @Test(arguments: [0, 3])
    func aLinkInAHouseholdSaysSoAndIsDropped(memberCount: Int) async {
        await startSignedIn(summary(memberCount: memberCount), phase: memberCount == 0 ? .setup : .ready)
        app.handle(url: link)
        #expect(app.showsAlreadyInHousehold)
        #expect(app.pendingInviteCode == nil)

        // Once: a later refresh has nothing to say.
        app.showsAlreadyInHousehold = false
        await app.refresh()
        #expect(!app.showsAlreadyInHousehold)
    }

    @Test func aLinkHeldWhileLoadingActsOnceTheAnswerIsIn() async {
        await households.hold()
        start(signedIn: true)
        await eventually { await households.heldCurrent == 1 }
        app.handle(url: link)
        #expect(!app.showsAlreadyInHousehold)
        #expect(app.pendingInviteCode == "K7M2PQ")
        await households.resolveCurrent(0, with: .success(summary(memberCount: 3)))
        await eventually { app.showsAlreadyInHousehold }
        #expect(app.pendingInviteCode == nil)
    }

    @Test(arguments: ["mealplanner://join/O0O0O0", "mealplanner://join", "https://join/K7M2PQ", "mealplanner://other/K7M2PQ"])
    func anUnusableLinkDoesNothing(raw: String) async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        app.handle(url: URL(string: raw)!)
        #expect(app.pendingInviteCode == nil)
        #expect(!app.showsAlreadyInHousehold)
    }

    // MARK: The setup draft

    /// Saved before the app starts, as one left over from an earlier run would be.
    private func leftOverDraft() {
        SetupDraft(people: [DraftPerson(name: "Sam", allergies: [.nuts])]).save(to: defaults)
    }

    @Test func aDraftIsGoneOnceTheAppIsReady() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        #expect(SetupDraft.load(from: defaults) == nil)
        #expect(app.setupNotice == .alreadySetUp)
    }

    @Test func aDraftIsGoneOnceAnAdultIsAskedWhoTheyAre() async {
        leftOverDraft()
        app.joinedThisSession = true
        await startSignedIn(summary(memberCount: 3), phase: .pickMe)
        #expect(SetupDraft.load(from: defaults) == nil)
        #expect(app.setupNotice == .alreadySetUp)
    }

    @Test func aDraftIsGoneWhenSetupIsLeftForReady() async {
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        leftOverDraft()
        await households.set(household: summary(memberCount: 3))
        await app.refresh()
        #expect(app.phase == .ready)
        #expect(SetupDraft.load(from: defaults) == nil)
        #expect(app.setupNotice == .alreadySetUp)
    }

    @Test func aDraftStaysWhileSetupIsStillToDo() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        #expect(SetupDraft.load(from: defaults) != nil)
        #expect(app.setupNotice == nil)
    }

    @Test func aDraftStaysWhileTheHouseholdCannotBeRead() async {
        leftOverDraft()
        await households.fail(current: ServiceError.offline)
        start(signedIn: true)
        await eventually { app.loadError != nil }
        #expect(app.phase == .loading)
        #expect(SetupDraft.load(from: defaults) != nil)
        #expect(app.setupNotice == nil)
    }

    // MARK: Notices

    /// The app as the next launch finds it.
    private func relaunched() -> AppModel {
        AppModel(auth: FakeSessions(), households: households, defaults: defaults)
    }

    @Test func anUnsentDraftIsNeverDroppedInSilence() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        #expect(app.setupNotice == .alreadySetUp)
        #expect(app.visibleSetupNotice == .alreadySetUp)
        #expect(SetupDraft.load(from: defaults) == nil)
    }

    // A draft an update can no longer read still held somebody's answers.
    @Test func aDraftThatCannotBeReadIsNotDroppedInSilenceEither() async {
        defaults.set(Data("old".utf8), forKey: "setupDraft.v1")
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        #expect(app.setupNotice == .alreadySetUp)
        #expect(!SetupDraft.isSaved(in: defaults))
    }

    @Test func theNoticeOutlivesTheApp() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        let auth = FakeSessions()
        let second = AppModel(auth: auth, households: households, defaults: defaults)
        #expect(second.setupNotice == .alreadySetUp)
        // Not until there is a screen for it to be said over.
        #expect(second.visibleSetupNotice == nil)
        Task { await second.start() }
        auth.send(true)
        await eventually { second.phase == .ready }
        #expect(second.visibleSetupNotice == .alreadySetUp)
    }

    @Test func theNoticeIsSaidOnce() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        app.dismissSetupNotice()
        #expect(app.setupNotice == nil)
        #expect(app.visibleSetupNotice == nil)
        #expect(relaunched().setupNotice == nil)
        await app.refresh()
        #expect(app.setupNotice == nil)
    }

    @Test func anAdultWhoMustPickFirstIsToldAfterwards() async {
        leftOverDraft()
        app.joinedThisSession = true
        await startSignedIn(summary(memberCount: 3), phase: .pickMe)
        #expect(app.setupNotice == .alreadySetUp)
        #expect(app.visibleSetupNotice == nil)
        app.joinedThisSession = false
        #expect(app.phase == .ready)
        #expect(app.visibleSetupNotice == .alreadySetUp)
    }

    @Test func signingOutPartWayIsSaid() async {
        await startSignedIn(summary(memberCount: 0), phase: .setup)
        leftOverDraft()
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == .signedOut)
        #expect(app.visibleSetupNotice == .signedOut)
        #expect(SetupDraft.load(from: defaults) == nil)
    }

    @Test func launchingSignedOutWithADraftIsSaid() async {
        leftOverDraft()
        start(signedIn: false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == .signedOut)
        #expect(app.visibleSetupNotice == .signedOut)
        #expect(SetupDraft.load(from: defaults) == nil)
        #expect(relaunched().setupNotice == .signedOut)
    }

    @Test func signingOutBeforeOKChangesTheNotice() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        #expect(app.setupNotice == .alreadySetUp)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == .signedOut)
        #expect(app.visibleSetupNotice == .signedOut)
    }

    @Test func signingOutWithNothingUnsentSaysNothing() async {
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.setupNotice == nil)
    }

    @Test func theOtherAlertGoesFirst() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        app.handle(url: link)
        #expect(app.showsAlreadyInHousehold)
        #expect(app.visibleSetupNotice == nil)
        app.showsAlreadyInHousehold = false
        #expect(app.visibleSetupNotice == .alreadySetUp)
    }

    @Test func theStoredNoticeHoldsNoAllergy() async {
        leftOverDraft()
        await startSignedIn(summary(memberCount: 3), phase: .ready)
        let stored = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Array(stored.keys) == ["setupNotice.v1"])
        #expect(stored["setupNotice.v1"] as? String == "alreadySetUp")
    }

    @Test func anUnknownStoredNoticeCountsAsNone() {
        defaults.set("somethingElse", forKey: "setupNotice.v1")
        #expect(relaunched().setupNotice == nil)
    }

    // The words are the design's, exactly.
    @Test func theNoticesSayWhatTheDesignSays() {
        #expect(SetupNotice.alreadySetUp.title == "Your family was already set up")
        #expect(SetupNotice.alreadySetUp.message
            == "We kept those answers, not the ones you just gave. Check everyone's allergies.")
        #expect(SetupNotice.signedOut.title == "You were signed out")
        #expect(SetupNotice.signedOut.message == "We cleared the answers you'd given, to keep them private. "
            + "Sign in again, then check everyone's allergies.")
    }

    // MARK: The offline households

    @Test(arguments: ["setup", "setupfails", "setupexists", "family"])
    func theOfflineHouseholdsForSetup(scenario: String) async throws {
        let households = OfflineHouseholds(scenario: scenario)
        let before = try #require(try await households.current())
        #expect((before.memberCount == 0) == (scenario != "family"))
        let draft = SetupDraft(people: [DraftPerson(name: "Sam", isMe: true), DraftPerson(name: "Leo", age: .y)])

        if scenario == "setupfails" {
            await #expect(throws: ServiceError.offline) { try await households.finishSetup(draft) }
            #expect(try await households.current() == before)
        }
        if scenario == "setupexists" {
            await #expect(throws: ServiceError.alreadySetUp) { try await households.finishSetup(draft) }
            #expect(try #require(try await households.current()).memberCount > 0)
        } else {
            try await households.finishSetup(draft)
            let after = try #require(try await households.current())
            #expect(after.memberCount == 2)
            #expect(after.myMemberID != nil)
        }
    }

    /// What was sent is what the tabs then show.
    @Test(arguments: ["setup", "setupunread"])
    func theOfflineHouseholdKeepsTheFamilyItIsSent(scenario: String) async throws {
        let households = OfflineHouseholds(scenario: scenario)
        let people = [
            DraftPerson(name: "Leo ", age: .y, allergies: [.soy, .nuts]),
            DraftPerson(name: "Sam", vegetarian: true, isMe: true),
        ]
        try await households.finishSetup(SetupDraft(people: people))
        // The first read of `setupunread` is spent here.
        _ = try? await households.current()

        let saved = try await households.members()
        #expect(saved.map(\.id) == people.map(\.id))
        #expect(saved.map(\.name) == ["Leo", "Sam"])
        #expect(saved.map(\.age) == [.y, .a])
        #expect(saved.map(\.position) == [0, 1])
        #expect(saved.map(\.allergies) == [[.nuts, .soy], []])
        #expect(saved.map(\.isVegetarian) == [false, true])
        #expect(try await households.current()?.myMemberID == people[1].id)
    }

    @Test func theOfflineHouseholdLinksNobodyUnlessOneIsMe() async throws {
        let households = OfflineHouseholds(scenario: "setup")
        try await households.finishSetup(SetupDraft(people: [DraftPerson(name: "Sam")]))
        #expect(try await households.members().count == 1)
        #expect(try #require(try await households.current()).myMemberID == nil)
    }

    /// The households the Family page is tested with.
    @Test func theOfflineFamilies() async throws {
        func people(_ scenario: String) async throws -> [MemberSummary] {
            try await OfflineHouseholds(scenario: scenario).members()
        }
        let family = try await people("family")
        #expect(family.map(\.name) == ["Sam", "Alex", "Leo", "Mia"])
        #expect(family.map(\.age) == [.a, .a, .y, .t])
        #expect(family.map(\.allergies) == [[], [], [.nuts], [.dairy]])
        #expect(family.map(\.isVegetarian) == [false, true, false, false])
        #expect(family.map(\.position) == [0, 1, 2, 3])

        let nine = try await people("familynine")
        #expect(nine.count == 9)
        #expect(nine.contains { $0.allergies?.count == 3 })
        #expect(nine.contains { $0.allergies == Allergen.allCases })
        #expect(try await people("familynew").filter { $0.allergies == nil }.count == 1)
        #expect(try await people("familylong").contains { $0.name == "Christopherson" && $0.age == .a })

        let fails = OfflineHouseholds(scenario: "familyfails")
        await #expect(throws: ServiceError.offline) { try await fails.members() }
        #expect(try await fails.members().count == 4)
    }

    @Test(arguments: [
        "family", "familyme", "familytwo", "familystuck", "familynine", "familynew", "familyfails", "familylong",
        "familycodefails", "familylinkfails",
    ])
    func whoTheOfflineFamiliesAreLinkedTo(scenario: String) async throws {
        let households = OfflineHouseholds(scenario: scenario)
        let household = try #require(try await households.current())
        // The first read of `familyfails` is spent here.
        _ = try? await households.members()
        let people = try await households.members()
        #expect(household.memberCount == people.count)
        #expect(household.myMemberID == (["family", "familylinkfails"].contains(scenario) ? nil : people[0].id))
        #expect(people[0].name == "Sam")
        let hasTwo = ["familytwo", "familystuck", "familycodefails"].contains(scenario)
        // And the first read of the invite in `familycodefails` here.
        if scenario == "familycodefails" {
            await #expect(throws: ServiceError.offline) { try await households.currentInvite() }
        }
        #expect(try await households.adultCount() == (hasTwo ? 2 : 1))
        #expect(try await households.currentInvite()?.code == (hasTwo ? "K7M2PQ" : nil))
    }

    @Test func anOfflineInviteIsKeptUntilAnotherIsMadeOrTheyLeave() async throws {
        let households = OfflineHouseholds(scenario: "familyme")
        let first = try await households.makeInvite()
        #expect(first.code == "K7M2PQ")
        #expect(try await households.currentInvite() == first)
        let second = try await households.makeInvite()
        #expect(second.code != first.code)
        #expect(InviteCode.normalise(second.code) == second.code)
        #expect(try await households.currentInvite() == second)
        try await households.leave()
        #expect(try await households.currentInvite() == nil)
    }

    @Test func theStuckHouseholdStaysAsItIs() async throws {
        let households = OfflineHouseholds(scenario: "familystuck")
        let before = try #require(try await households.current())
        await #expect(throws: ServiceError.offline) { try await households.makeInvite() }
        await #expect(throws: ServiceError.offline) { try await households.leave() }
        #expect(try await households.current() == before)
        #expect(try await households.currentInvite()?.code == "K7M2PQ")

        let auth = OfflineAuth(isSignedIn: true, canSignOut: false)
        await #expect(throws: ServiceError.offline) { try await auth.signOut() }
        var changes = auth.sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == true)
    }

    /// The way out of setup, when it fails.
    @Test func theOfflineSetupThatCannotBeLeft() async throws {
        let stuck = OfflineHouseholds(scenario: "setupstuck")
        let before = try #require(try await stuck.current())
        #expect(before.memberCount == 0)
        await #expect(throws: ServiceError.offline) { try await stuck.leave() }
        #expect(try await stuck.current() == before)

        let leaves = OfflineHouseholds(scenario: "setup")
        try await leaves.leave()
        #expect(try await leaves.current() == nil)
    }

    /// Another device sets the family up after this one has opened setup.
    @Test func theOfflineSetupThatAnotherDeviceFinishes() async throws {
        let households = OfflineHouseholds(scenario: "setupelsewhere")
        let before = try #require(try await households.current())
        #expect(before.memberCount == 0)
        let after = try #require(try await households.current())
        #expect(after.id == before.id)
        #expect(after.memberCount == (try await households.members().count))
        #expect(after.memberCount > 0)
    }

    /// `nonestuck` is `none`, but for signing out.
    @Test(arguments: ["none", "nonestuck", "setup", "setupstuck", "familyme", "familystuck"])
    func whereSigningOutFailsOffline(scenario: String) async throws {
        let app = try #require(offlineModel(arguments: ["-signedIn", scenario]))
        Task { await app.start() }
        await eventually { app.phase != .loading }
        #expect((app.phase == .needsHousehold) == scenario.hasPrefix("none"))
        let isStuck = scenario.hasSuffix("stuck")
        do {
            try await app.signOutByChoice()
            #expect(!isStuck)
        } catch {
            #expect(isStuck)
            #expect(ServiceError.from(error) == .offline)
        }
        await eventually { (app.phase == .signedOut) == !isStuck }
    }

    /// As on the server. A new one would look like another household.
    @Test func theOfflineHouseholdIsTheSameOneAfterLinking() async throws {
        let households = OfflineHouseholds(scenario: "family")
        let before = try #require(try await households.current())
        let sam = try #require(try await households.members().first)
        try await households.linkMe(to: sam.id)
        let after = try #require(try await households.current())
        #expect(after.id == before.id)
        #expect(after.myMemberID == sam.id)
    }

    @Test func whereLinkingFailsOffline() async throws {
        let households = OfflineHouseholds(scenario: "familylinkfails")
        let before = try #require(try await households.current())
        let sam = try #require(try await households.members().first)
        for _ in 1...2 {
            await #expect(throws: ServiceError.offline) { try await households.linkMe(to: sam.id) }
        }
        #expect(try await households.current() == before)
    }

    @Test func offlineSignOutEndsTheSession() async throws {
        let auth = OfflineAuth(isSignedIn: true)
        var changes = auth.sessionChanges.makeAsyncIterator()
        #expect(await changes.next() == true)
        try await auth.signOut()
        #expect(await changes.next() == false)
        // For anyone who asks afterwards too.
        var later = auth.sessionChanges.makeAsyncIterator()
        #expect(await later.next() == false)
    }

    // MARK: Create or join

    private func needsHousehold() async -> CreateOrJoinModel {
        await startSignedIn(nil, phase: .needsHousehold)
        return CreateOrJoinModel(app: app)
    }

    @Test func aPendingCodeOpensTheJoinScreenFilledIn() async {
        let model = await needsHousehold()
        #expect(!model.isJoining)
        app.handle(url: link)
        model.takePendingCode()
        #expect(model.isJoining)
        #expect(model.code == "K7M2PQ")
        #expect(app.pendingInviteCode == nil)
        // Only filled in. Joining is the parent's choice.
        #expect(await households.calls == [.current])
    }

    @Test func aLinkThatArrivesWhileJoiningWaitsAndThenSaysSo() async {
        let model = await needsHousehold()
        await households.hold()
        model.code = "K7M2PQ"
        let join = Task { await model.join() }
        await eventually { await households.calls.count == 2 }
        app.handle(url: URL(string: "mealplanner://join/ABCDEF")!)
        model.takePendingCode()
        #expect(model.code == "K7M2PQ")
        #expect(app.pendingInviteCode == "ABCDEF")
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 3)))
        await join.value
        #expect(app.showsAlreadyInHousehold)
        #expect(app.pendingInviteCode == nil)
    }

    @Test func aCodeThatCannotBeOneIsNotSent() async {
        let model = await needsHousehold()
        model.showJoin()
        model.code = "O0O0O0"
        await model.join()
        #expect(model.error == ServiceError.codeDoesNotWork.message)
        #expect(model.isCodeWrong)
        #expect(await households.calls == [.current])
    }

    @Test func aCodeThatIsTooShortIsNotSent() async {
        let model = await needsHousehold()
        model.showJoin()
        model.code = "K7M"
        await model.join()
        #expect(model.error == ServiceError.codeDoesNotWork.message)
        #expect(model.isCodeWrong)
        #expect(await households.calls == [.current])
    }

    @Test(arguments: [ServiceError.tooManyAttempts, .codeDoesNotWork, .offline])
    func aRefusedCodeIsExplained(failure: ServiceError) async {
        let model = await needsHousehold()
        await households.fail(action: failure)
        model.code = "k7m2 pq"
        await model.join()
        #expect(model.error == failure.message)
        #expect(!model.isBusy)
        #expect(!model.isIn)
        #expect(!app.joinedThisSession)
        #expect(await households.calls.last == .join("K7M2PQ"))
    }

    @Test func editingARefusedCodeTakesTheRefusalAway() async {
        let model = await needsHousehold()
        await households.fail(action: ServiceError.codeDoesNotWork)
        model.showJoin()
        model.code = "K7M2PQ"
        await model.join()
        #expect(model.isCodeWrong)
        // The field may write the same text again.
        model.code = "K7M2PQ"
        #expect(model.isCodeWrong)
        model.code = "K7M2P"
        #expect(!model.isCodeWrong)
        #expect(model.error == nil)
    }

    @Test(arguments: [ServiceError.tooManyAttempts, .offline])
    func aRefusalThatIsNotAboutTheCodeStaysAsItIsEdited(failure: ServiceError) async {
        let model = await needsHousehold()
        await households.fail(action: failure)
        model.code = "K7M2PQ"
        await model.join()
        #expect(!model.isCodeWrong)
        model.code = "K7M2P"
        #expect(model.error == failure.message)
    }

    // The link's code may be the very one that was just refused.
    @Test(arguments: ["ABCDEF", "K7M2PQ"])
    func aCodeFromALinkClearsAnOldRefusal(refused: String) async {
        let model = await needsHousehold()
        await households.fail(action: ServiceError.codeDoesNotWork)
        model.showJoin()
        model.code = refused
        await model.join()
        #expect(model.isCodeWrong)
        app.handle(url: link)
        model.takePendingCode()
        #expect(model.code == "K7M2PQ")
        #expect(model.error == nil)
        #expect(!model.isCodeWrong)
    }

    @Test func joiningGoesToWhichIsYou() async {
        let model = await needsHousehold()
        await households.set(household: summary(memberCount: 3))
        model.code = "K7M2PQ"
        await model.join()
        #expect(app.joinedThisSession)
        #expect(app.phase == .pickMe)
        #expect(model.error == nil)
    }

    @Test func joinIsSentOnce() async {
        let model = await needsHousehold()
        await households.hold()
        model.code = "K7M2PQ"
        let first = Task { await model.join() }
        await eventually { await households.calls.count == 2 }
        #expect(model.isBusy)
        await model.join()
        await model.create()
        #expect(await households.calls == [.current, .join("K7M2PQ")])
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 3)))
        await first.value
    }

    @Test func creatingGoesToSetupAndIsSentOnce() async {
        let model = await needsHousehold()
        await households.hold()
        let first = Task { await model.create() }
        await eventually { await households.calls.count == 2 }
        await model.create()
        #expect(await households.calls == [.current, .create])
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 0)))
        await first.value
        #expect(app.phase == .setup)
        #expect(!app.joinedThisSession)
    }

    @Test func aFailedCreateIsExplained() async {
        let model = await needsHousehold()
        await households.fail(action: ServiceError.offline)
        await model.create()
        #expect(model.error == ServiceError.offline.message)
        #expect(!model.isIn)
        #expect(!model.isBusy)
    }

    @Test(arguments: [true, false])
    func aWriteThatWorkedIsNotAskedForAgainWhenTheRefreshFails(joining: Bool) async {
        let model = await needsHousehold()
        await households.fail(current: ServiceError.offline)
        model.code = "K7M2PQ"
        if joining { await model.join() } else { await model.create() }
        #expect(model.isIn)
        #expect(model.isNotRead)
        #expect(model.error == nil)
        #expect(app.phase == .needsHousehold)
        #expect(app.loadError == ServiceError.offline.message)

        // Neither goes out again.
        await model.join()
        await model.create()
        let write: FakeHouseholds.Call = joining ? .join("K7M2PQ") : .create
        #expect(await households.calls == [.current, write, .current])

        await households.fail(current: nil)
        await households.set(household: summary(memberCount: 3))
        await model.retry()
        #expect(app.phase == (joining ? .pickMe : .ready))
        #expect(app.loadError == nil)
    }

    // VoiceOver hears the same from create and from join.
    @Test(arguments: [true, false])
    func theAnnouncementSaysWhatWentWrong(joining: Bool) async {
        let model = await needsHousehold()
        model.code = "K7M2PQ"
        #expect(model.announcement == nil)

        await households.fail(action: ServiceError.tooManyAttempts)
        if joining { await model.join() } else { await model.create() }
        #expect(model.announcement == ServiceError.tooManyAttempts.message)

        // The write works and the read that follows does not.
        await households.fail(action: nil)
        await households.fail(current: ServiceError.offline)
        if joining { await model.join() } else { await model.create() }
        #expect(model.announcement == ServiceError.offline.message)

        await model.retry()
        #expect(model.announcement == ServiceError.offline.message)
    }

    @Test func aJoinThatWorksHasNothingToAnnounce() async {
        let model = await needsHousehold()
        // Left over from a read that failed earlier.
        await households.fail(current: ServiceError.offline)
        await app.refresh()
        #expect(model.announcement == nil)
        await households.fail(current: nil)
        await households.set(household: summary(memberCount: 3))
        model.code = "K7M2PQ"
        await model.join()
        #expect(model.announcement == nil)
        // Nor, as it leaves, a "could not be read" screen to flash up and lay its own table.
        #expect(model.isIn && !model.isNotRead)
    }

    // The reply to a join that worked was lost, so it is tried again.
    @Test(arguments: [false, true])
    func aRepeatedJoinStillAsksWhichIsYou(isLinked: Bool) async {
        let model = await needsHousehold()
        await households.fail(action: ServiceError.alreadyInHousehold)
        await households.set(household: summary(memberCount: 3, myMemberID: isLinked ? UUID() : nil))
        model.code = "K7M2PQ"
        await model.join()
        #expect(app.phase == (isLinked ? .ready : .pickMe))
        #expect(model.error == nil)
    }

    @Test(arguments: [false, true])
    func aRepeatedJoinWhoseReadFailsOffersTheRetry(isLinked: Bool) async {
        let model = await needsHousehold()
        await households.fail(action: ServiceError.alreadyInHousehold)
        await households.fail(current: ServiceError.offline)
        model.code = "K7M2PQ"
        await model.join()
        #expect(model.isIn)
        #expect(model.error == nil)
        #expect(app.joinedThisSession)
        #expect(model.announcement == ServiceError.offline.message)

        await households.fail(current: nil)
        await households.set(household: summary(memberCount: 3, myMemberID: isLinked ? UUID() : nil))
        await model.retry()
        #expect(app.phase == (isLinked ? .ready : .pickMe))
    }

    @Test func creatingForgetsAnEarlierJoin() async {
        let model = await needsHousehold()
        app.joinedThisSession = true
        await households.set(household: summary(memberCount: 3))
        await model.create()
        #expect(!app.joinedThisSession)
        #expect(app.phase == .ready)
    }

    @Test func alreadyInAHouseholdMovesOnToIt() async {
        let model = await needsHousehold()
        await households.fail(action: ServiceError.alreadyInHousehold)
        await households.set(household: summary(memberCount: 0))
        await model.create()
        #expect(app.phase == .setup)
    }

    @Test func aJoinThatEndsAfterSigningOutLeavesNoMark() async {
        let model = await needsHousehold()
        await households.hold()
        model.code = "K7M2PQ"
        let join = Task { await model.join() }
        await eventually { await households.calls.count == 2 }
        auth.send(false)
        await eventually { app.phase == .signedOut }
        await households.release()
        await join.value
        #expect(!app.joinedThisSession)
        #expect(app.phase == .signedOut)
    }

    // MARK: Which is you

    private let adult = MemberSummary(
        id: UUID(), name: "Sam", age: .a, position: 0, allergies: [], isVegetarian: false
    )
    private let child = MemberSummary(
        id: UUID(), name: "Mia", age: .c, position: 1, allergies: [], isVegetarian: false
    )

    private func pickMe(members: [MemberSummary]) async -> WhichIsYouModel {
        await households.set(members: members)
        app.joinedThisSession = true
        await startSignedIn(summary(memberCount: members.count), phase: .pickMe)
        return WhichIsYouModel(app: app)
    }

    @Test func onlyAdultsAreListed() async {
        let model = await pickMe(members: [adult, child])
        #expect(model.list == .loading)
        await model.load()
        #expect(model.list == .loaded([adult]))
    }

    @Test func aFailedListCanBeTriedAgain() async {
        let model = await pickMe(members: [adult])
        await households.fail(action: ServiceError.offline)
        await model.load()
        #expect(model.list == .failed(ServiceError.offline.message))
        await households.fail(action: nil)
        await model.load()
        #expect(model.list == .loaded([adult]))
    }

    @Test func pickingAPersonLinksThemAndMovesOn() async {
        let model = await pickMe(members: [adult])
        await households.set(household: summary(memberCount: 1, myMemberID: adult.id))
        await model.pick(adult)
        #expect(await households.calls == [.current, .linkMe(adult.id), .current])
        #expect(app.phase == .ready)
    }

    @Test func aPersonIsPickedOnce() async {
        let model = await pickMe(members: [adult])
        await households.hold()
        let first = Task { await model.pick(adult) }
        await eventually { await households.calls.count == 2 }
        #expect(model.pickingID == adult.id)
        await model.pick(adult)
        model.notOnList()
        #expect(app.phase == .pickMe)
        #expect(await households.calls == [.current, .linkMe(adult.id)])
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 1, myMemberID: adult.id)))
        await first.value
    }

    @Test func theLabelSaysWhoIsBeingLinked() async {
        let model = await pickMe(members: [adult])
        #expect(model.label(for: adult) == "Sam")
        await households.hold()
        let pick = Task { await model.pick(adult) }
        await eventually { await households.calls.count == 2 }
        #expect(model.label(for: adult) == "Choosing Sam")
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 1, myMemberID: adult.id)))
        await pick.value
    }

    @Test func aFailedLinkIsExplained() async {
        let model = await pickMe(members: [adult])
        await households.fail(action: ServiceError.offline)
        await model.pick(adult)
        #expect(model.error == ServiceError.offline.message)
        #expect(model.pickingID == nil)
        #expect(app.phase == .pickMe)
    }

    /// The server made the link, and the reply was lost.
    @Test func aLinkMadeAfterAllMovesOn() async {
        let model = await pickMe(members: [adult])
        await households.set(household: summary(memberCount: 1, myMemberID: adult.id))
        await households.fail(action: ServiceError.offline)
        await model.pick(adult)
        await eventually { model.isLinked }
        #expect(app.phase == .ready)
    }

    /// On the tabs, where the phase is ready before and after.
    @Test func aLinkThatCannotBeReadBackIsNotSaidToHaveWorked() async {
        let household = summary(memberCount: 1)
        await households.set(members: [adult])
        await startSignedIn(household, phase: .ready)
        let model = WhichIsYouModel(app: app)
        await households.fail(current: ServiceError.offline)
        await model.pick(adult)
        #expect(!model.isLinked)
        #expect(model.error == ServiceError.offline.message)
        #expect(model.pickingID == nil)

        await households.fail(current: nil)
        await households.set(household: HouseholdSummary(
            id: household.id, name: household.name, memberCount: 1, myMemberID: adult.id
        ))
        await model.pick(adult)
        #expect(model.isLinked)
        #expect(model.error == nil)
    }

    /// Someone else was linked meanwhile, on another device. The household is what counts.
    @Test func beingSomeoneElseIsNotLinked() async {
        await households.set(members: [adult])
        await startSignedIn(summary(memberCount: 2), phase: .ready)
        await households.set(household: summary(memberCount: 2, myMemberID: child.id))
        let model = WhichIsYouModel(app: app)
        await model.pick(adult)
        #expect(!model.isLinked)
        #expect(model.error == "Something went wrong. Try again.")
    }

    @Test func notOnTheListGoesStraightOn() async {
        let model = await pickMe(members: [adult])
        model.notOnList()
        #expect(app.phase == .ready)
        #expect(!app.joinedThisSession)
    }
}

/// Holds whatever waits at it until it is opened, or for 20 seconds.
final class Gate: Sendable {
    private let isOpen = OSAllocatedUnfairLock(initialState: false)

    func open() { isOpen.withLock { $0 = true } }

    func wait() async throws {
        for _ in 0..<20_000 {
            if isOpen.withLock({ $0 }) { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("The gate was never opened")
    }
}

/// Session changes sent by hand.
final class FakeSessions: AuthServicing {
    let sessionChanges: AsyncStream<Bool>
    private let continuation: AsyncStream<Bool>.Continuation
    private let signOutAction = OSAllocatedUnfairLock<@Sendable () async throws -> Void>(initialState: {})

    init() {
        (sessionChanges, continuation) = AsyncStream.makeStream()
    }

    func send(_ signedIn: Bool) { continuation.yield(signedIn) }
    /// What a sign-out does before it returns. Nothing until this is called.
    func onSignOut(_ action: @escaping @Sendable () async throws -> Void) {
        signOutAction.withLock { $0 = action }
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws {}
    func sendEmailCode(to email: String) async throws {}
    func verifyEmailCode(email: String, code: String) async throws {}
    func signOut() async throws { try await signOutAction.withLock { $0 }() }
}

actor FakeHouseholds: HouseholdServicing {
    enum Call: Equatable {
        case current, create, join(String), members, linkMe(UUID), finishSetup, leave
        case currentInvite, makeInvite, adultCount
    }

    private(set) var calls: [Call] = []
    /// The drafts `finishSetup` was given, in order.
    private(set) var sent: [SetupDraft] = []
    private(set) var household: HouseholdSummary?
    private var people: [MemberSummary] = []
    private var currentFailure: (any Error)?
    private var actionFailure: (any Error)?
    /// For the one call only, whatever else fails.
    private var failures: [(call: Call, error: any Error)] = []
    private var invite: Invite?
    private var adults = 1
    private var whenLeaving: @Sendable () -> Void = {}
    private var holding = false
    private var heldActions: [CheckedContinuation<Void, Never>] = []
    private var currents: [CheckedContinuation<Result<HouseholdSummary?, any Error>, Never>?] = []

    /// How many reads of the household are being held, answered ones included.
    var heldCurrent: Int { currents.count }

    func set(household: HouseholdSummary?) { self.household = household }
    func set(members: [MemberSummary]) { people = members }
    func fail(current: (any Error)?) { currentFailure = current }
    func fail(action: (any Error)?) { actionFailure = action }
    /// This call fails, and no other. Nil lets it work again.
    func fail(_ call: Call, with error: (any Error)?) {
        failures.removeAll { $0.call == call }
        if let error { failures.append((call, error)) }
    }
    /// The code that works now.
    func set(invite: Invite?) { self.invite = invite }
    func set(adults: Int) { self.adults = adults }
    /// Done as each leave arrives, before it is answered or held.
    func onLeave(_ action: @escaping @Sendable () -> Void) { whenLeaving = action }
    /// Calls made from now on wait to be answered.
    func hold() { holding = true }
    /// Lets the held writes go. Reads stay held until each is answered.
    func release() {
        heldActions.forEach { $0.resume() }
        heldActions = []
    }
    /// Lets go only the write that has waited longest.
    func releaseFirst() {
        guard !heldActions.isEmpty else {
            Issue.record("No write is being held")
            return
        }
        heldActions.removeFirst().resume()
    }
    /// Lets go only the write that has waited least.
    func releaseLast() {
        guard !heldActions.isEmpty else {
            Issue.record("No write is being held")
            return
        }
        heldActions.removeLast().resume()
    }
    /// Lets everything go, reads too, and holds nothing more.
    func stopHolding() {
        holding = false
        release()
        for index in currents.indices where currents[index] != nil {
            resolveCurrent(index, with: currentFailure.map { .failure($0) } ?? .success(household))
        }
    }
    func resolveCurrent(_ index: Int, with result: Result<HouseholdSummary?, any Error>) {
        guard currents.indices.contains(index), let held = currents[index] else {
            Issue.record("No read \(index) is being held")
            return
        }
        currents[index] = nil
        held.resume(returning: result)
    }

    func current() async throws -> HouseholdSummary? {
        calls.append(.current)
        if holding {
            giveUpLater()
            return try await withCheckedContinuation { currents.append($0) }.get()
        }
        if let currentFailure { throw currentFailure }
        return household
    }

    func create() async throws { try await record(.create) }
    func join(code: String) async throws { try await record(.join(code)) }
    func currentInvite() async throws -> Invite? {
        try await record(.currentInvite)
        return invite
    }
    /// K7M2PQ, and then W4XR8T.
    func makeInvite() async throws -> Invite {
        try await record(.makeInvite)
        let new = Invite(code: invite?.code == "K7M2PQ" ? "W4XR8T" : "K7M2PQ", expiresAt: .distantFuture)
        invite = new
        return new
    }
    func adultCount() async throws -> Int {
        try await record(.adultCount)
        return adults
    }
    func finishSetup(_ draft: SetupDraft) async throws {
        sent.append(draft)
        try await record(.finishSetup)
    }
    func members() async throws -> [MemberSummary] {
        try await record(.members)
        return people
    }
    func linkMe(to memberID: UUID) async throws { try await record(.linkMe(memberID)) }
    func leave() async throws {
        whenLeaving()
        try await record(.leave)
    }

    /// Nothing is held for ever. A broken guard can leave a call that no test will answer, and a
    /// time limit alone does not end that: a held call does not hear that it has been cancelled.
    private func giveUpLater() {
        Task {
            try? await Task.sleep(for: .seconds(20))
            abandon()
        }
    }

    private func abandon() {
        let reads = currents.indices.filter { currents[$0] != nil }
        guard !heldActions.isEmpty || !reads.isEmpty else { return }
        Issue.record("A call was held and never answered")
        holding = false
        release()
        for index in reads { resolveCurrent(index, with: .failure(CancellationError())) }
    }

    private func record(_ call: Call) async throws {
        calls.append(call)
        if holding {
            giveUpLater()
            await withCheckedContinuation { heldActions.append($0) }
            // A real call hears of it sooner.
            try Task.checkCancellation()
        }
        if let failure = failures.first(where: { $0.call == call }) { throw failure.error }
        if let actionFailure { throw actionFailure }
    }
}
