import os
import SwiftUI
import Testing
@testable import MealPlanner

/// Signing out and leaving: what is asked, and what is said when it fails.
// The time limit is there so that something that never answers fails a test instead of hanging the run.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class LeavingTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "LeavingTests-\(UUID())"
    private let defaults: UserDefaults
    private let app: AppModel
    private let ours = summary(memberCount: 2)
    private let offline = "You're offline. Check your connection and try again."

    init() {
        defaults = UserDefaults(suiteName: suite)!
        app = AppModel(auth: auth, households: households, defaults: defaults)
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// Waits for what another task does. Bounded, so a model that never does it fails the test.
    private func eventually(_ condition: () async -> Bool) async {
        for _ in 0..<5000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out")
    }

    /// Lets anything already started finish, before saying that nothing happened.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(30))
    }

    private func timesAsked(_ call: FakeHouseholds.Call) async -> Int {
        await households.calls.count { $0 == call }
    }

    /// For an adult on the tabs.
    private func leaving(patience: Duration = .seconds(5)) async -> LeavingModel {
        await households.set(members: [member("Sam")])
        await households.set(household: ours)
        let app = app
        Task { await app.start() }
        auth.send(true)
        await eventually { app.phase == .ready }
        return LeavingModel(app: app, patience: patience)
    }

    /// The same, in setup or at "Set up your household".
    private func leaving(in household: HouseholdSummary?, at phase: AppPhase) async -> LeavingModel {
        await households.set(household: household)
        let app = app
        Task { await app.start() }
        auth.send(true)
        await eventually { app.phase == phase }
        return LeavingModel(app: app)
    }

    // MARK: What is said before leaving

    @Test func onlyOthersWereToldThatAnythingIsKept() {
        #expect(LeaveWarning(adults: 1) == .onlyAdult)
        #expect(LeaveWarning(adults: 2) == .othersStay)
        #expect(LeaveWarning(adults: 9) == .othersStay)
        #expect(LeaveWarning(adults: nil) == .unknown)
        // There is always the one who is asking.
        #expect(LeaveWarning(adults: 0) == .unknown)
        #expect(LeaveWarning(adults: -1) == .unknown)
    }

    @Test func theWordsAreTheDesigns() {
        #expect(LeaveWarning.onlyAdult.message
            == "You're the only adult in it, so everything saved here will be deleted for good.")
        #expect(LeaveWarning.onlyAdult.button == "Leave and delete")
        #expect(LeaveWarning.othersStay.message
            == "The other adults keep the plan and the list. You'll need a new code to come back.")
        #expect(LeaveWarning.othersStay.button == "Leave")
        #expect(LeaveWarning.unknown.message
            == "If you're the only adult in it, everything saved here will be deleted for good.")
        #expect(LeaveWarning.unknown.button == "Leave")

        let signOut = LeavingModel.Alert.signOut
        #expect(signOut.title == "Sign out of Meal Planner on this device?")
        #expect(signOut.message == "Your family stays saved. Sign in again to see it.")
        #expect(LeavingModel.Alert.leave(.unknown).title == "Leave this household?")
        #expect(LeavingModel.Alert.leave(.unknown).message == LeaveWarning.unknown.message)
        #expect(LeavingModel.Alert.signOutFailed("Why").title == "We couldn't sign you out")
        #expect(LeavingModel.Alert.leaveFailed("Why").title == "You're still in this household")
        #expect(LeavingModel.Alert.leaveFailed("Why").message == "Why")

        #expect(LeavingModel.Alert.goBack.title == "Go back to the start?")
        #expect(LeavingModel.Alert.goBack.message == "The answers you've given so far will be cleared.")
        #expect(LeavingModel.Alert.goBackFailed("Why").title == "We couldn't go back")
        #expect(LeavingModel.Alert.goBackFailed("Why").message == "Why")
        #expect(LeavingModel.Alert.signOutAndClear.title == signOut.title)
        #expect(LeavingModel.Alert.signOutAndClear.message == LeavingModel.Alert.goBack.message)
    }

    @Test(arguments: [(1, .onlyAdult), (2, .othersStay), (0, .unknown)] as [(Int, LeaveWarning)])
    func theAdultsAreCountedFirst(adults: Int, warning: LeaveWarning) async {
        let leaving = await leaving()
        await households.set(adults: adults)
        await leaving.askToLeave()
        #expect(leaving.alert == .leave(warning))
        #expect(leaving.step == nil)
        #expect(await timesAsked(.leave) == 0)
    }

    @Test func aFailedCountIsUnknown() async {
        let leaving = await leaving()
        await households.set(adults: 2)
        await households.fail(.adultCount, with: ServiceError.offline)
        await leaving.askToLeave()
        #expect(leaving.alert == .leave(.unknown))
    }

    @Test func aSlowCountIsNotWaitedFor() async {
        let leaving = await leaving(patience: .milliseconds(100))
        await households.set(adults: 2)
        await households.hold()
        let ask = Task { await leaving.askToLeave() }
        await eventually { leaving.step == .counting }
        #expect(leaving.alert == nil)
        await ask.value
        #expect(leaving.alert == .leave(.unknown))
        // Too late: the words that were read must not change under them.
        await households.release()
        await settle()
        #expect(leaving.alert == .leave(.unknown))
    }

    @Test func theCountIsWaitedForFiveSeconds() async {
        let leaving = await leaving()
        await households.hold()
        let start = ContinuousClock.now
        await leaving.askToLeave()
        let waited = ContinuousClock.now - start
        #expect(waited >= .seconds(5) && waited < .seconds(9))
        #expect(leaving.alert == .leave(.unknown))
        await households.release()
    }

    @Test func aSecondTapCountsNothingMore() async {
        let leaving = await leaving()
        await households.hold()
        let ask = Task { await leaving.askToLeave() }
        await eventually { await timesAsked(.adultCount) == 1 }
        await leaving.askToLeave()
        leaving.askToSignOut()
        #expect(leaving.alert == nil)
        #expect(await timesAsked(.adultCount) == 1)
        await households.release()
        await ask.value
        #expect(leaving.alert == .leave(.onlyAdult))
    }

    /// The others may be gone when they come back to it.
    @Test(arguments: [false, true])
    func theQuestionDoesNotOutliveTheAppBeingPutAway(isStillCounting: Bool) async {
        let leaving = await leaving()
        await households.set(adults: 2)
        if isStillCounting { await households.hold() }
        let ask = Task { await leaving.askToLeave() }
        if isStillCounting {
            await eventually { leaving.step == .counting }
        } else {
            await ask.value
            #expect(leaving.alert == .leave(.othersStay))
        }
        leaving.putAway()
        #expect(leaving.alert == nil)
        #expect(leaving.step == nil)
        await households.release()
        await ask.value
        #expect(leaving.alert == nil)
    }

    /// Put away while they were being counted, and asked again since. The others may have left in between.
    @Test func aCountFromBeforeDoesNotAnswerTheNextQuestion() async {
        let leaving = await leaving()
        await households.hold()
        let first = Task { await leaving.askToLeave() }
        await eventually { await timesAsked(.adultCount) == 1 }
        leaving.putAway()
        let second = Task { await leaving.askToLeave() }
        await eventually { await timesAsked(.adultCount) == 2 }
        await households.set(adults: 2)
        await households.releaseFirst()
        await first.value
        #expect(leaving.alert == nil)
        #expect(leaving.step == .counting)
        await households.set(adults: 1)
        await households.release()
        await second.value
        #expect(leaving.alert == .leave(.onlyAdult))
    }

    // MARK: Leaving

    /// Has read the words for leaving, and says yes.
    private func agreeToLeave(_ leaving: LeavingModel) async -> Task<Void, Never> {
        await leaving.askToLeave()
        return Task { await leaving.leave() }
    }

    @Test func leavingGoesToTheStart() async {
        let leaving = await leaving()
        await agreeToLeave(leaving).value
        #expect(app.phase == .needsHousehold)
        #expect(leaving.alert == nil)
        #expect(leaving.step == nil)
        #expect(await timesAsked(.leave) == 1)
    }

    @Test func nothingIsLeftWithoutAYes() async {
        let leaving = await leaving()
        await leaving.leave()
        await leaving.askToLeave()
        leaving.dismiss()
        await leaving.leave()
        #expect(await timesAsked(.leave) == 0)
        #expect(leaving.alert == nil)
        #expect(app.phase == .ready)
    }

    @Test func aFailedLeaveSaysTheyAreStillIn() async {
        let leaving = await leaving()
        await households.fail(.leave, with: ServiceError.offline)
        await agreeToLeave(leaving).value
        #expect(leaving.alert == .leaveFailed(offline))
        #expect(app.phase == .ready)
        leaving.dismiss()
        #expect(leaving.alert == nil)
    }

    /// The server did it, and only the reply was lost.
    @Test func aLeaveThatWorkedAfterAllSaysNothing() async {
        let leaving = await leaving()
        await leaving.askToLeave()
        await households.fail(.leave, with: ServiceError.offline)
        await households.set(household: nil)
        await leaving.leave()
        #expect(app.phase == .needsHousehold)
        #expect(leaving.alert == nil)
        #expect(leaving.step == nil)
    }

    /// As above, but whether they are out can't be read for a while.
    @Test func beingOutTakesBackThatTheyAreStillIn() async {
        let leaving = await leaving(patience: .milliseconds(100))
        await leaving.askToLeave()
        await households.fail(.leave, with: ServiceError.offline)
        await households.hold()
        let leave = Task { await leaving.leave() }
        await eventually { await timesAsked(.leave) == 1 }
        await households.release()
        await leave.value
        #expect(leaving.alert == .leaveFailed(offline))
        let held = await households.heldCurrent
        await households.resolveCurrent(held - 1, with: .success(nil))
        await eventually { app.phase == .needsHousehold }
        #expect(leaving.alert == nil)
    }

    /// It joined a leave that was already out, about the household before this one.
    @Test func aLeaveThatWasAboutAnotherHouseholdSaysTheyAreStillIn() async {
        let leaving = await leaving()
        let app = app
        await households.hold()
        let old = Task { try await app.leaveHousehold() }
        await eventually { await timesAsked(.leave) == 1 }
        // A read shows them out before the reply comes, and then in the next one.
        for (index, household) in [nil, summary(memberCount: 2)].enumerated() {
            let read = Task { await app.refresh() }
            await eventually { await households.heldCurrent == index + 1 }
            await households.resolveCurrent(index, with: .success(household))
            _ = await read.value
        }
        #expect(app.phase == .ready)

        let ask = Task { await leaving.askToLeave() }
        await eventually { await timesAsked(.adultCount) == 1 }
        // The count, and not the leave, which has waited longer.
        await households.releaseLast()
        await ask.value
        let leave = Task { await leaving.leave() }
        await eventually { leaving.step == .leaving }
        await settle()
        await households.release()
        await leave.value
        _ = try? await old.value
        #expect(await timesAsked(.leave) == 1)
        #expect(app.phase == .ready)
        #expect(leaving.alert == .leaveFailed("Something went wrong. Try again."))
    }

    @Test func theMenuIsBusyUntilTheyAreOut() async {
        let leaving = await leaving()
        await leaving.askToLeave()
        await households.hold()
        let leave = Task { await leaving.leave() }
        await eventually { leaving.step == .leaving }
        #expect(leaving.alert == nil)
        await leaving.leave()
        await leaving.askToLeave()
        leaving.askToSignOut()
        #expect(leaving.alert == nil)
        await households.release()
        await leave.value
        #expect(await timesAsked(.leave) == 1)
        #expect(leaving.step == nil)
    }

    /// Asked about one household, and by then they are in another.
    @Test func theQuestionIsOnlyAboutTheHouseholdItWasAskedOf() async {
        let leaving = await leaving()
        await leaving.askToLeave()
        #expect(leaving.alert == .leave(.onlyAdult))
        await households.set(household: summary(memberCount: 3))
        await app.refresh()
        #expect(leaving.alert == nil)
        await leaving.leave()
        #expect(await timesAsked(.leave) == 0)
    }

    // MARK: Signing out

    /// Has been asked whether to sign out, and says yes.
    private func agreeToSignOut(_ leaving: LeavingModel) -> Task<Void, Never> {
        leaving.askToSignOut()
        return Task { await leaving.signOut() }
    }

    @Test func signingOutIsAskedFirst() async {
        let leaving = await leaving()
        await leaving.signOut()
        leaving.askToSignOut()
        #expect(leaving.alert == .signOut)
        leaving.dismiss()
        await leaving.signOut()
        #expect(app.phase == .ready)

        await agreeToSignOut(leaving).value
        #expect(app.phase == .signedOut)
        #expect(app.setupNotice == nil)
        #expect(leaving.alert == nil)
        #expect(leaving.step == nil)
    }

    @Test func aFailedSignOutSaysSo() async {
        let leaving = await leaving()
        auth.onSignOut { throw ServiceError.offline }
        await agreeToSignOut(leaving).value
        #expect(leaving.alert == .signOutFailed(offline))
        #expect(app.phase == .ready)
        leaving.dismiss()
        #expect(leaving.alert == nil)
    }

    /// The session ended by itself while the call was out, and someone else has signed in.
    @Test func theNextPersonHearsNothingOfIt() async {
        let leaving = await leaving()
        let gate = Gate()
        auth.onSignOut {
            try await gate.wait()
            throw ServiceError.offline
        }
        let signOut = agreeToSignOut(leaving)
        await eventually { leaving.step == .signingOut }
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(leaving.step == nil)
        auth.send(true)
        await eventually { app.phase == .ready }
        // And is not held up by it.
        leaving.askToSignOut()
        #expect(leaving.alert == .signOut)
        gate.open()
        await signOut.value
        #expect(leaving.alert == .signOut)
    }

    /// The reply to a leave comes long after they are out, and by then something else is being asked: of the
    /// next person to sign in, or of the same one in their next household.
    @Test(arguments: [false, true])
    func aLateLeaveTakesNoLaterQuestionAway(signedOut: Bool) async {
        let leaving = await leaving()
        let app = app
        await leaving.askToLeave()
        await households.hold()
        let leave = Task { await leaving.leave() }
        await eventually { await timesAsked(.leave) == 1 }
        if signedOut {
            auth.send(false)
            await eventually { app.phase == .signedOut }
            auth.send(true)
        } else {
            Task { await app.refresh() }
            await eventually { await households.heldCurrent == 1 }
            await households.resolveCurrent(0, with: .success(nil))
            await eventually { app.phase == .needsHousehold }
            Task { await app.refresh() }
        }
        let index = signedOut ? 0 : 1
        await eventually { await households.heldCurrent == index + 1 }
        await households.resolveCurrent(index, with: .success(summary(memberCount: 2)))
        await eventually { app.phase == .ready }
        // And they are not held up by it.
        #expect(leaving.step == nil)
        leaving.askToSignOut()
        #expect(leaving.alert == .signOut)
        await households.stopHolding()
        await leave.value
        #expect(leaving.alert == .signOut)
    }

    /// A question or a failure left on screen when the session ends.
    @Test(arguments: [
        .signOut, .signOutFailed(ServiceError.offline.message), .leaveFailed(ServiceError.offline.message),
    ] as [LeavingModel.Alert])
    func nothingIsAskedOfTheNextPerson(left: LeavingModel.Alert) async {
        let leaving = await leaving()
        switch left {
        case .signOut:
            leaving.askToSignOut()
        case .signOutFailed:
            auth.onSignOut { throw ServiceError.offline }
            await agreeToSignOut(leaving).value
        case .leave, .leaveFailed, .goBack, .goBackFailed, .signOutAndClear:
            await households.fail(.leave, with: ServiceError.offline)
            await agreeToLeave(leaving).value
        }
        #expect(leaving.alert == left)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(leaving.alert == nil)
        auth.send(true)
        await eventually { app.phase == .ready }
        #expect(leaving.alert == nil)
    }

    // MARK: Going back from setup

    /// On the first screen of setup, part way through, with Sam's nut allergy given.
    private func inSetup() async -> (LeavingModel, SetupModel) {
        let leaving = await leaving(in: summary(memberCount: 0), at: .setup)
        let setup = SetupModel(app: app, patience: .milliseconds(500))
        setup.draft.people[0].name = "Sam"
        setup.draft.people[0].allergies = [.nuts]
        return (leaving, setup)
    }

    private var allergiesOnThePhone: [Set<Allergen>]? { SetupDraft.load(from: defaults)?.people.map(\.allergies) }

    @Test func goingBackIsAskedFirst() async {
        let (leaving, setup) = await inSetup()
        await leaving.goBack()
        leaving.askToGoBack(from: setup)
        #expect(leaving.alert == .goBack)
        // Nothing is held up by a question.
        #expect(leaving.step == nil && !setup.isLocked)
        // "Keep going"
        leaving.dismiss()
        #expect(leaving.alert == nil)
        await leaving.goBack()
        #expect(await timesAsked(.leave) == 0)
        #expect(allergiesOnThePhone == [[.nuts]])

        leaving.askToGoBack(from: setup)
        await leaving.goBack()
        #expect(app.phase == .needsHousehold)
        #expect(await timesAsked(.leave) == 1)
        #expect(leaving.alert == nil && leaving.step == nil)
        #expect(allergiesOnThePhone == nil)
        #expect(app.setupNotice == nil)
    }

    @Test func itIsNotAskedWhereThereIsNoWayBackToTheStart() async {
        let (leaving, setup) = await inSetup()
        setup.closePerson()
        setup.next()
        leaving.askToGoBack(from: setup)
        #expect(leaving.alert == nil)
    }

    @Test func whenTheyCannotGoBackItIsSaidAndEveryAnswerStays() async {
        let (leaving, setup) = await inSetup()
        await households.fail(.leave, with: ServiceError.offline)
        leaving.askToGoBack(from: setup)
        await leaving.goBack()
        #expect(leaving.alert == .goBackFailed(offline))
        #expect(leaving.step == nil && !setup.isLocked)
        #expect(app.phase == .setup)
        #expect(allergiesOnThePhone == [[.nuts]])
        leaving.dismiss()
        #expect(leaving.alert == nil)
    }

    @Test func aSecondTapWhileTheyAreGoingBackSendsNothing() async {
        let (leaving, setup) = await inSetup()
        leaving.askToGoBack(from: setup)
        await households.hold()
        let goBack = Task { await leaving.goBack() }
        await eventually { leaving.step == .goingBack }
        #expect(leaving.alert == nil)
        await leaving.goBack()
        leaving.askToGoBack(from: setup)
        #expect(leaving.alert == nil)
        await eventually { await households.heldCurrent == 1 }
        await settle()
        #expect(await households.heldCurrent == 1)
        await households.stopHolding()
        await goBack.value
        #expect(await timesAsked(.leave) == 1)
        #expect(app.phase == .needsHousehold)
        #expect(leaving.step == nil)
    }

    /// Another adult finishes setting the same household up while the question is up, or while what went
    /// wrong is.
    @Test(arguments: [false, true])
    func nothingMoreIsSaidOnceTheFamilyIsSetUp(itFailed: Bool) async {
        let (leaving, setup) = await inSetup()
        leaving.askToGoBack(from: setup)
        if itFailed {
            await households.fail(.leave, with: ServiceError.offline)
            await leaving.goBack()
        }
        #expect(leaving.alert == (itFailed ? .goBackFailed(offline) : .goBack))
        let here = await households.household
        await households.set(household: here.map {
            HouseholdSummary(id: $0.id, name: $0.name, memberCount: 2, myMemberID: nil)
        })
        await app.refresh()
        #expect(app.phase == .ready)
        #expect(leaving.alert == nil)
        let sent = await timesAsked(.leave)
        await leaving.goBack()
        #expect(await timesAsked(.leave) == sent)
        #expect(app.visibleSetupNotice == .alreadySetUp)
    }

    /// They may have changed their mind by the time they are back, and it takes one tap to ask again.
    @Test func theQuestionAboutGoingBackDoesNotOutliveTheAppBeingPutAway() async {
        let (leaving, setup) = await inSetup()
        leaving.askToGoBack(from: setup)
        leaving.putAway()
        #expect(leaving.alert == nil)
        await leaving.goBack()
        #expect(await timesAsked(.leave) == 0)
        #expect(!setup.isLocked)

        // Why it failed is still said.
        await households.fail(.leave, with: ServiceError.offline)
        leaving.askToGoBack(from: setup)
        await leaving.goBack()
        leaving.putAway()
        #expect(leaving.alert == .goBackFailed(offline))
    }

    /// The session ends while it is on its way, and the next person is setting up too.
    @Test func theNextPersonInSetupHearsNothingOfIt() async {
        let (leaving, setup) = await inSetup()
        leaving.askToGoBack(from: setup)
        await households.hold()
        let goBack = Task { await leaving.goBack() }
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(households.household))
        await eventually { await timesAsked(.leave) == 1 }
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(leaving.step == nil)
        auth.send(true)
        await eventually { await households.heldCurrent == 2 }
        await households.resolveCurrent(1, with: .success(summary(memberCount: 0)))
        await eventually { app.phase == .setup }
        let next = SetupModel(app: app)
        leaving.askToGoBack(from: next)
        #expect(leaving.alert == .goBack)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await goBack.value
        #expect(leaving.alert == .goBack)
        #expect(!next.isLocked)
    }

    // MARK: Signing out from "Set up your household"

    private func leftOverDraft() {
        SetupDraft(people: [DraftPerson(name: "Sam", allergies: [.nuts])]).save(to: defaults)
    }

    @Test func signingOutFromTheStartAsksNothingWhenThereIsNothingToLose() async {
        let leaving = await leaving(in: nil, at: .needsHousehold)
        let model = CreateOrJoinModel(app: app, leaving: leaving)
        await model.signOut()
        #expect(app.phase == .signedOut)
        #expect(app.setupNotice == nil)
        #expect(leaving.alert == nil && leaving.step == nil)
    }

    /// The household went by itself, so the answers for it were kept, allergies and all.
    @Test func signingOutFromTheStartAsksWhenThereAreAnswersToClear() async {
        leftOverDraft()
        let leaving = await leaving(in: nil, at: .needsHousehold)
        let model = CreateOrJoinModel(app: app, leaving: leaving)
        await model.signOut()
        #expect(app.phase == .needsHousehold)
        #expect(leaving.alert == .signOutAndClear)
        #expect(!model.isBusy)
        leaving.dismiss()
        await leaving.signOut()
        #expect(app.phase == .needsHousehold)
        #expect(allergiesOnThePhone == [[.nuts]])

        await model.signOut()
        await leaving.signOut()
        #expect(app.phase == .signedOut)
        #expect(allergiesOnThePhone == nil)
        // They chose it, so there is nothing to tell them.
        #expect(app.setupNotice == nil)
    }

    /// What it asks is no longer so once they are in a household.
    @Test func theQuestionAboutTheAnswersIsOnlyForTheStart() async {
        leftOverDraft()
        let leaving = await leaving(in: nil, at: .needsHousehold)
        await CreateOrJoinModel(app: app, leaving: leaving).signOut()
        #expect(leaving.alert == .signOutAndClear)
        await households.set(household: summary(memberCount: 0))
        await app.refresh()
        #expect(app.phase == .setup)
        #expect(leaving.alert == nil)
        await leaving.signOut()
        #expect(app.phase == .setup)
    }

    @Test(arguments: [false, true])
    func aFailedSignOutFromTheStartSaysSo(hasAnswers: Bool) async {
        if hasAnswers { leftOverDraft() }
        let leaving = await leaving(in: nil, at: .needsHousehold)
        let model = CreateOrJoinModel(app: app, leaving: leaving)
        auth.onSignOut { throw ServiceError.offline }
        await model.signOut()
        if hasAnswers { await leaving.signOut() }
        #expect(leaving.alert == .signOutFailed(offline))
        #expect(app.phase == .needsHousehold)
        #expect(!model.isBusy)
        #expect(SetupDraft.isSaved(in: defaults) == hasAnswers)
    }

    /// Nothing else there responds while it is on its way, and a second tap sends nothing. A link that
    /// comes meanwhile waits, and is taken if they turn out to stay.
    @Test func nothingElseRespondsWhileTheyAreSigningOut() async {
        let leaving = await leaving(in: nil, at: .needsHousehold)
        let model = CreateOrJoinModel(app: app, leaving: leaving)
        let (gate, asked) = (Gate(), OSAllocatedUnfairLock(initialState: 0))
        auth.onSignOut {
            asked.withLock { $0 += 1 }
            try await gate.wait()
            throw ServiceError.offline
        }
        let signOut = Task { await model.signOut() }
        await eventually { asked.withLock { $0 } == 1 }
        #expect(leaving.step == .signingOut)
        #expect(model.isBusy)

        await model.signOut()
        model.showJoin()
        #expect(!model.isJoining)
        await model.create()
        app.pendingInviteCode = "K7M2PQ"
        model.takePendingCode()
        #expect(app.pendingInviteCode == "K7M2PQ")
        #expect(!model.isJoining)
        await settle()
        #expect(asked.withLock { $0 } == 1)
        #expect(await timesAsked(.create) == 0)

        gate.open()
        await signOut.value
        #expect(!model.isBusy)
        model.takePendingCode()
        #expect(model.isJoining)
        #expect(model.code == "K7M2PQ")
    }

    /// Nor can they sign out part way through starting a household.
    @Test func nobodySignsOutFromTheStartWhileSomethingIsInHand() async {
        let leaving = await leaving(in: nil, at: .needsHousehold)
        let model = CreateOrJoinModel(app: app, leaving: leaving)
        await households.hold()
        let create = Task { await model.create() }
        await eventually { model.progress == .creating }
        await model.signOut()
        #expect(app.phase == .needsHousehold)
        #expect(leaving.step == nil && leaving.alert == nil)
        await households.set(household: summary(memberCount: 0))
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.stopHolding()
        await create.value
        #expect(app.phase == .setup)
    }

    // MARK: On screen

    /// The alert over the window, waiting for one if need be.
    private func alert(in window: UIWindow) async -> UIAlertController? {
        for _ in 0..<500 {
            var top = window.rootViewController
            while let next = top?.presentedViewController { top = next }
            if let up = top as? UIAlertController, !up.isBeingDismissed { return up }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }

    /// It waits its turn behind the notice, and is put up once that has gone.
    @Test func theAppsOwnAlertsComeFirst() async throws {
        let app = app
        let leaving = await leaving()
        await leaving.askToLeave()
        app.showsAlreadyInHousehold = true
        let window = try host(RootView(app: app, leaving: leaving))
        defer { window.isHidden = true }
        let first = try #require(await alert(in: window))
        #expect(first.title == "You're already in a household.")
        app.showsAlreadyInHousehold = false
        await eventually { await alert(in: window)?.title == "Leave this household?" }
        let second = try #require(await alert(in: window))
        #expect(second.message == LeaveWarning.onlyAdult.message)
        #expect(second.actions.map(\.title) == ["Leave and delete", "Cancel"])
        #expect(second.actions.map(\.style) == [.destructive, .cancel])
    }

    /// The question is up when an invite link opens. That is said first, and the question comes back. None
    /// of the answers are held up meanwhile.
    @Test func aLinkDoesNotLoseTheQuestionAboutGoingBack() async throws {
        let (leaving, setup) = await inSetup()
        let window = try host(RootView(app: app, leaving: leaving))
        defer { window.isHidden = true }
        leaving.askToGoBack(from: setup)
        let question = try #require(await alert(in: window))
        #expect(question.title == "Go back to the start?")
        #expect(question.message == "The answers you've given so far will be cleared.")
        #expect(question.actions.map(\.title) == ["Clear and go back", "Keep going"])
        #expect(question.actions.map(\.style) == [.destructive, .cancel])

        app.handle(url: URL(string: "mealplanner://join/k7m2pq")!)
        await eventually { await alert(in: window)?.title == "You're already in a household." }
        #expect(!setup.isLocked)
        app.showsAlreadyInHousehold = false
        await eventually { await alert(in: window)?.title == "Go back to the start?" }
        #expect(!setup.isLocked)
        #expect(await timesAsked(.leave) == 0)
    }

    /// It opens while they are on their way instead, and then it fails.
    @Test func aLinkDoesNotLoseWhyTheyCouldNotGoBack() async throws {
        let (leaving, setup) = await inSetup()
        let window = try host(RootView(app: app, leaving: leaving))
        defer { window.isHidden = true }
        await households.fail(.leave, with: ServiceError.offline)
        leaving.askToGoBack(from: setup)
        app.handle(url: URL(string: "mealplanner://join/k7m2pq")!)
        await leaving.goBack()
        await eventually { await alert(in: window)?.title == "You're already in a household." }
        #expect(!setup.isLocked)
        app.showsAlreadyInHousehold = false
        await eventually { await alert(in: window)?.title == "We couldn't go back" }
        let why = try #require(await alert(in: window))
        #expect(why.message == offline)
        #expect(why.actions.map(\.title) == ["OK"])
    }
}
