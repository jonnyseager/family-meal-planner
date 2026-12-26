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
    private func inSetup(patience: Duration = .milliseconds(500)) async -> (LeavingModel, SetupModel) {
        let leaving = await leaving(in: summary(memberCount: 0), at: .setup)
        let setup = SetupModel(app: app, patience: patience)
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

    enum WayOn: CaseIterable { case nextAndBack, done, openingSomeone }

    /// A link was opened with the question up, say, and as that alert went they carried on. The question does
    /// not come up over another screen, nor when they are back on this one.
    @Test(arguments: WayOn.allCases)
    func theQuestionIsGoneOnceTheyHaveMovedOn(by way: WayOn) async {
        let (leaving, setup) = await inSetup()
        if way != .done { setup.closePerson() }
        leaving.askToGoBack(from: setup)
        #expect(leaving.alert == .goBack)
        switch way {
        case .nextAndBack:
            setup.next()
            #expect(leaving.alert == nil)
            setup.back()
        case .done:
            setup.closePerson()
        case .openingSomeone:
            setup.openPerson(setup.draft.people[0].id)
            #expect(leaving.alert == nil)
            setup.closePerson()
        }
        #expect(setup.canLeave)
        #expect(leaving.alert == nil)
        await leaving.goBack()
        #expect(await timesAsked(.leave) == 0)

        // It can be asked again, and an answer that changes meanwhile leaves it up.
        leaving.askToGoBack(from: setup)
        setup.draft.people[0].allergies = [.nuts, .egg]
        #expect(leaving.alert == .goBack)
    }

    /// Nor is it up while there is no way back, though they are where they were.
    @Test func theQuestionIsGoneWhileThereIsNoWayBack() async {
        let (leaving, setup) = await inSetup()
        leaving.askToGoBack(from: setup)
        await households.hold()
        let leave = Task { await setup.leaveSetup() }
        await eventually { setup.isLeaving }
        #expect(!setup.canLeave)
        #expect(leaving.alert == nil)
        await answerNextRead(.failure(ServiceError.offline))
        await leave.value
    }

    /// It failed once. They ask again and move on before they say yes, so nothing is sent.
    @Test func noOldReasonIsGivenForATryThatSentNothing() async {
        let (leaving, setup) = await inSetup()
        await households.fail(.leave, with: ServiceError.offline)
        leaving.askToGoBack(from: setup)
        await leaving.goBack()
        #expect(leaving.alert == .goBackFailed(offline))
        leaving.dismiss()

        leaving.askToGoBack(from: setup)
        setup.closePerson()
        setup.next()
        await leaving.goBack()
        #expect(leaving.alert == nil)
        await setup.leaveSetup()
        #expect(setup.leaveError == nil)
        #expect(await timesAsked(.leave) == 1)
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
        let theirs = summary(memberCount: 0)
        await households.resolveCurrent(1, with: .success(theirs))
        await eventually { app.phase == .setup }
        let next = SetupModel(app: app)
        leaving.askToGoBack(from: next)
        #expect(leaving.alert == .goBack)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await goBack.value
        #expect(leaving.alert == .goBack)
        // Their household is read again for it.
        await eventually { await households.heldCurrent == 3 }
        await households.resolveCurrent(2, with: .success(theirs))
        await settle()
        #expect(leaving.alert == .goBack)
        #expect(!next.isLocked)
    }

    // MARK: An invite link on the way out

    enum Place: CaseIterable { case tabs, setup }

    private let link = URL(string: "mealplanner://join/k7m2pq")!

    /// Has asked to leave from there and said yes. Everything is held, and the server has been asked. The
    /// setup is only to be kept: nothing else holds it here.
    private func onTheWayOut(
        from place: Place, patience: Duration = .seconds(5)
    ) async -> (LeavingModel, SetupModel?, Task<Void, Never>) {
        if place == .tabs {
            let leaving = await leaving(patience: patience)
            await leaving.askToLeave()
            await households.hold()
            let leave = Task { await leaving.leave() }
            await eventually { await timesAsked(.leave) == 1 }
            return (leaving, nil, leave)
        }
        let (leaving, setup) = await inSetup(patience: patience)
        leaving.askToGoBack(from: setup)
        await households.hold()
        let leave = Task { await leaving.goBack() }
        await answerNextRead(.success(households.household))
        await eventually { await timesAsked(.leave) == 1 }
        return (leaving, setup, leave)
    }

    /// How many reads have been answered while everything is held.
    private var answered = 0

    /// Waits for the household to be read, and answers.
    private func answerNextRead(_ answer: Result<HouseholdSummary?, any Error>) async {
        let index = answered
        answered += 1
        await eventually { await households.heldCurrent > index }
        await households.resolveCurrent(index, with: answer)
    }

    /// The code is kept, and nothing is said about it yet.
    private func expectTheCodeWaits(_ here: SourceLocation = #_sourceLocation) {
        #expect(app.pendingInviteCode == "K7M2PQ", sourceLocation: here)
        #expect(!app.showsAlreadyInHousehold, sourceLocation: here)
    }

    /// The code has gone, and they have been told why.
    private func expectTheyAreToldTheyAreIn(_ here: SourceLocation = #_sourceLocation) {
        #expect(app.pendingInviteCode == nil, sourceLocation: here)
        #expect(app.showsAlreadyInHousehold, sourceLocation: here)
    }

    /// Leaving to join a partner, they open the partner's link before the reply comes. It is used as it would
    /// be if they had opened it at "Set up your household".
    @Test(arguments: Place.allCases, [false, true])
    func aLinkIsUsedOnceTheyAreOut(place: Place, replyIsLost: Bool) async {
        let (leaving, _, leave) = await onTheWayOut(from: place)
        app.handle(url: link)
        expectTheCodeWaits()
        if replyIsLost { await households.fail(.leave, with: ServiceError.offline) }
        await households.release()
        if replyIsLost {
            await eventually { await households.heldCurrent > answered }
            expectTheCodeWaits()
            await answerNextRead(.success(nil))
        }
        await leave.value
        #expect(app.phase == .needsHousehold)
        #expect(leaving.alert == nil)
        expectTheCodeWaits()

        let start = CreateOrJoinModel(app: app, leaving: leaving)
        start.takePendingCode()
        #expect(start.isJoining)
        #expect(start.code == "K7M2PQ")
        #expect(app.pendingInviteCode == nil)
    }

    /// A read shows that they are out before the reply comes.
    @Test(arguments: Place.allCases)
    func aLinkIsUsedAsSoonAsTheyAreSeenToBeOut(place: Place) async {
        let (_, _, leave) = await onTheWayOut(from: place)
        app.handle(url: link)
        let app = app
        let read = Task { await app.refresh() }
        await answerNextRead(.success(nil))
        _ = await read.value
        #expect(app.phase == .needsHousehold)
        expectTheCodeWaits()
        await households.release()
        await leave.value
        expectTheCodeWaits()
    }

    /// Whether they are still in is known only once it has been read again. Why it failed is said after that
    /// they are in one.
    @Test(arguments: Place.allCases)
    func aLinkIsNoUseIfTheyAreStillIn(place: Place) async {
        let (leaving, setup, leave) = await onTheWayOut(from: place)
        app.handle(url: link)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await eventually { await households.heldCurrent > answered }
        await settle()
        expectTheCodeWaits()
        await answerNextRead(.success(households.household))
        await leave.value
        expectTheyAreToldTheyAreIn()
        #expect(leaving.alert == (place == .tabs ? .leaveFailed(offline) : .goBackFailed(offline)))
        #expect(setup?.isLocked != true)

        // The next one is no use at once.
        app.showsAlreadyInHousehold = false
        app.handle(url: link)
        expectTheyAreToldTheyAreIn()
    }

    /// Nor does the code wait for ever. If it turns out later that they were out, that they are in is taken
    /// back.
    @Test(arguments: Place.allCases)
    func aLinkDoesNotWaitForEver(place: Place) async {
        let (_, setup, leave) = await onTheWayOut(from: place, patience: .milliseconds(300))
        app.handle(url: link)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await leave.value
        expectTheyAreToldTheyAreIn()
        await answerNextRead(.success(nil))
        await eventually { app.phase == .needsHousehold }
        #expect(!app.showsAlreadyInHousehold)
        #expect(app.pendingInviteCode == nil)
        #expect(setup?.isLocked != true)
    }

    /// They are out of that one, and in another by now.
    @Test(arguments: Place.allCases, [0, 3])
    func aLinkIsNoUseInTheNextHousehold(place: Place, memberCount: Int) async {
        let (_, _, leave) = await onTheWayOut(from: place)
        app.handle(url: link)
        let app = app
        let read = Task { await app.refresh() }
        await answerNextRead(.success(summary(memberCount: memberCount)))
        _ = await read.value
        expectTheyAreToldTheyAreIn()
        await households.release()
        await leave.value
        #expect(app.phase == (memberCount == 0 ? .setup : .ready))
        #expect(app.pendingInviteCode == nil)
    }

    /// Before they go back to the start the household is read, and nothing has been sent. A link waits for that
    /// too, and another adult has set the family up.
    @Test func aLinkIsNoUseWhenTheyDoNotGoBackAfterAll() async {
        let (leaving, setup) = await inSetup()
        leaving.askToGoBack(from: setup)
        let here = await households.household
        await households.hold()
        let goBack = Task { await leaving.goBack() }
        await eventually { await households.heldCurrent == 1 }
        app.handle(url: link)
        expectTheCodeWaits()
        await answerNextRead(.success(here.map {
            HouseholdSummary(id: $0.id, name: $0.name, memberCount: 2, myMemberID: nil)
        }))
        await goBack.value
        #expect(app.phase == .ready)
        expectTheyAreToldTheyAreIn()
        #expect(app.setupNotice == .alreadySetUp)
        #expect(await timesAsked(.leave) == 0)
    }

    /// Opened under the question, before they have said yes, it is no use, as ever.
    @Test(arguments: Place.allCases)
    func aLinkUnderTheQuestionIsNotKept(place: Place) async {
        let leaving: LeavingModel
        var setup: SetupModel?
        if place == .tabs {
            leaving = await self.leaving()
            await leaving.askToLeave()
        } else {
            let (model, inHand) = await inSetup()
            (leaving, setup) = (model, inHand)
            leaving.askToGoBack(from: inHand)
        }
        app.handle(url: link)
        expectTheyAreToldTheyAreIn()
        #expect(leaving.alert != nil)
        #expect(setup?.isLocked != true)
    }

    /// Nobody but the person who opened the link gets the code. Nor does the old leave touch the next one's.
    @Test(arguments: Place.allCases, [false, true])
    func theCodeGoesWithASignOut(place: Place, fails: Bool) async {
        let (_, setup, leave) = await onTheWayOut(from: place)
        app.handle(url: link)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        #expect(app.pendingInviteCode == nil)
        #expect(!app.showsAlreadyInHousehold)

        auth.send(true)
        await answerNextRead(.success(nil))
        await eventually { app.phase == .needsHousehold }
        #expect(app.pendingInviteCode == nil)
        app.handle(url: URL(string: "mealplanner://join/w4xr8t")!)
        if fails { await households.fail(.leave, with: ServiceError.offline) }
        await households.set(household: nil)
        await households.stopHolding()
        await leave.value
        #expect(app.phase == .needsHousehold)
        #expect(app.pendingInviteCode == "W4XR8T")
        #expect(!app.showsAlreadyInHousehold)
        #expect(setup?.leaveError == nil)
    }

    /// Seen to be out of it, and then back in with a new code, all before the reply comes. They are not on
    /// their way out any more.
    @Test func theCodeDoesNotWaitOnceTheyAreBackIn() async {
        let (_, _, leave) = await onTheWayOut(from: .tabs)
        let app = app
        for answer in [nil, ours] {
            let read = Task { await app.refresh() }
            await answerNextRead(.success(answer))
            _ = await read.value
        }
        #expect(app.phase == .ready)
        app.handle(url: link)
        expectTheyAreToldTheyAreIn()
        await households.release()
        await leave.value
    }

    /// Signed out and in again, they are on their way out of the same household a second time. The code waits
    /// for that, and not for the first time to end.
    @Test(arguments: [false, true])
    func theCodeWaitsForTheLeaveOfThisSession(firstFails: Bool) async {
        let (leaving, _, old) = await onTheWayOut(from: .tabs)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await answerNextRead(.success(ours))
        await eventually { app.phase == .ready }
        let ask = Task { await leaving.askToLeave() }
        await eventually { await timesAsked(.adultCount) == 2 }
        await households.releaseLast()
        await ask.value
        let new = Task { await leaving.leave() }
        await eventually { await timesAsked(.leave) == 2 }
        app.handle(url: link)

        if firstFails { await households.fail(.leave, with: ServiceError.offline) }
        await households.releaseFirst()
        await answerNextRead(.success(ours))
        await old.value
        await settle()
        expectTheCodeWaits()
        await households.fail(.leave, with: nil)
        await households.release()
        await new.value
        #expect(app.phase == .needsHousehold)
        expectTheCodeWaits()
    }

    /// Or they are not on their way out of it any more, whatever becomes of the first time.
    @Test func theCodeDoesNotWaitForTheLeaveOfTheLastSession() async {
        let (_, _, old) = await onTheWayOut(from: .tabs)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await answerNextRead(.success(ours))
        await eventually { app.phase == .ready }
        app.handle(url: link)
        expectTheyAreToldTheyAreIn()
        await households.stopHolding()
        await old.value
    }

    // MARK: A lost reply after a sign-out

    /// The same adult is back, and has been read as still in it. The server did it all the same, and the reply
    /// to that is lost. Nobody waits for the read that puts it right.
    @Test(arguments: Place.allCases)
    func theHouseholdIsReadAgainWhenTheReplyIsLostAfterASignOut(place: Place) async {
        let (leaving, setup, leave) = await onTheWayOut(from: place, patience: .seconds(60))
        let here = await households.household
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await answerNextRead(.success(here))
        await eventually { app.phase == (place == .tabs ? .ready : .setup) }

        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await leave.value
        await answerNextRead(.success(nil))
        await eventually { app.phase == .needsHousehold }
        #expect(leaving.alert == nil)
        #expect(setup?.leaveError == nil)
        #expect(await timesAsked(.leave) == 1)
    }

    /// Someone else is signed in by now. Their household is read once more, and that is all.
    @Test(arguments: Place.allCases)
    func someoneElsesHouseholdIsOnlyReadAgain(place: Place) async {
        let (leaving, _, leave) = await onTheWayOut(from: place)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        let theirs = summary(memberCount: 0)
        auth.send(true)
        await answerNextRead(.success(theirs))
        await eventually { app.phase == .setup }
        let next = SetupModel(app: app)
        next.draft.people[0].name = "Ana"
        next.draft.people[0].allergies = [.egg]
        let (draft, before) = (next.draft, await households.calls)

        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await leave.value
        await answerNextRead(.success(theirs))
        await settle()
        #expect(await households.calls == before + [.current])
        #expect(app.phase == .setup)
        #expect(app.householdID == theirs.id)
        #expect(SetupDraft.load(from: defaults) == draft)
        #expect(next.draft == draft)
        #expect(!next.isLocked)
        #expect(app.pendingInviteCode == nil)
        #expect(!app.showsAlreadyInHousehold)
        #expect(leaving.alert == nil)
    }

    /// In no household yet, they have an invite of their own by now.
    @Test func anInviteTheNextPersonHasOpenedIsKept() async {
        let (_, _, leave) = await onTheWayOut(from: .tabs)
        auth.send(false)
        await eventually { app.phase == .signedOut }
        auth.send(true)
        await answerNextRead(.success(nil))
        await eventually { app.phase == .needsHousehold }
        app.handle(url: link)
        expectTheCodeWaits()

        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await leave.value
        await answerNextRead(.success(nil))
        await settle()
        #expect(app.phase == .needsHousehold)
        expectTheCodeWaits()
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

    /// The question about going back is up, a link has opened, and that they are in a household is up instead.
    private func toldOverTheQuestion() async throws -> (UIWindow, SetupModel, UIAlertController) {
        let (leaving, setup) = await inSetup()
        let window = try host(RootView(app: app, leaving: leaving))
        leaving.askToGoBack(from: setup)
        await eventually { await alert(in: window)?.title == "Go back to the start?" }
        app.handle(url: link)
        await eventually { await alert(in: window)?.title == "You're already in a household." }
        let told = try #require(await alert(in: window))
        await eventually { !told.isBeingPresented }
        return (window, setup, told)
    }

    /// SwiftUI closes an alert for reasons of its own too, and then nobody may have read it.
    @Test func thatTheyAreInAHouseholdIsPutUpAgainIfItIsClosedWithoutOK() async throws {
        let (window, _, told) = try await toldOverTheQuestion()
        defer { window.isHidden = true }
        told.dismiss(animated: false)
        await eventually { await alert(in: window).map { $0 !== told } == true }
        #expect(await alert(in: window)?.title == "You're already in a household.")
        #expect(app.showsAlreadyInHousehold)
    }

    /// Then the question under it is back, and that they are in a household is not said again.
    @Test func thatTheyAreInAHouseholdIsSettledByOK() async throws {
        let wasOn = try setAccessibility(on: true)
        defer { _ = try? setAccessibility(on: wasOn) }
        let (window, setup, told) = try await toldOverTheQuestion()
        defer { window.isHidden = true }
        #expect(told.actions.map(\.title) == ["OK"])
        try #require(told.view.element(labelled: "OK")).accessibilityActivate()
        await eventually { await alert(in: window)?.title == "Go back to the start?" }
        #expect(!app.showsAlreadyInHousehold)
        // Longer than there is between two alerts. Nothing happens, so there is only time to wait for.
        try await Task.sleep(for: .seconds(2))
        #expect(await alert(in: window)?.title == "Go back to the start?")
        #expect(!app.showsAlreadyInHousehold)
        #expect(!setup.isLocked)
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
