import Foundation
import Testing
@testable import MealPlanner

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

    private let adult = MemberSummary(id: UUID(), name: "Sam", age: .a, position: 0)
    private let child = MemberSummary(id: UUID(), name: "Mia", age: .c, position: 1)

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

    @Test func notOnTheListGoesStraightOn() async {
        let model = await pickMe(members: [adult])
        model.notOnList()
        #expect(app.phase == .ready)
        #expect(!app.joinedThisSession)
    }
}

/// Session changes sent by hand.
final class FakeSessions: AuthServicing {
    let sessionChanges: AsyncStream<Bool>
    private let continuation: AsyncStream<Bool>.Continuation

    init() {
        (sessionChanges, continuation) = AsyncStream.makeStream()
    }

    func send(_ signedIn: Bool) { continuation.yield(signedIn) }

    func signInWithApple(idToken: String, rawNonce: String) async throws {}
    func sendEmailCode(to email: String) async throws {}
    func verifyEmailCode(email: String, code: String) async throws {}
    func signOut() async throws {}
}

actor FakeHouseholds: HouseholdServicing {
    enum Call: Equatable {
        case current, create, join(String), members, linkMe(UUID), finishSetup
    }

    private(set) var calls: [Call] = []
    /// The drafts `finishSetup` was given, in order.
    private(set) var sent: [SetupDraft] = []
    private var household: HouseholdSummary?
    private var people: [MemberSummary] = []
    private var currentFailure: (any Error)?
    private var actionFailure: (any Error)?
    private var holding = false
    private var heldActions: [CheckedContinuation<Void, Never>] = []
    private var currents: [CheckedContinuation<Result<HouseholdSummary?, any Error>, Never>?] = []

    /// How many reads of the household are being held, answered ones included.
    var heldCurrent: Int { currents.count }

    func set(household: HouseholdSummary?) { self.household = household }
    func set(members: [MemberSummary]) { people = members }
    func fail(current: (any Error)?) { currentFailure = current }
    func fail(action: (any Error)?) { actionFailure = action }
    /// Calls made from now on wait to be answered.
    func hold() { holding = true }
    /// Lets the held writes go. Reads stay held until each is answered.
    func release() {
        heldActions.forEach { $0.resume() }
        heldActions = []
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
    func invite() async throws -> String { "K7M2PQ" }
    func finishSetup(_ draft: SetupDraft) async throws {
        sent.append(draft)
        try await record(.finishSetup)
    }
    func members() async throws -> [MemberSummary] {
        try await record(.members)
        return people
    }
    func linkMe(to memberID: UUID) async throws { try await record(.linkMe(memberID)) }
    func leave() async throws {}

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
        }
        if let actionFailure { throw actionFailure }
    }
}
