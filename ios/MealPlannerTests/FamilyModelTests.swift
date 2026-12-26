import Foundation
import Testing
@testable import MealPlanner

// The time limit is there so that something that never answers fails a test instead of hanging the run.
@Suite(.timeLimit(.minutes(1)))
@MainActor
final class FamilyModelTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "FamilyModelTests-\(UUID())"
    private let app: AppModel
    private let ourID = UUID()
    private let sam = member("Sam")
    private let leo = member("Leo", age: .y, position: 1, allergies: [.nuts])
    /// Leo, saved with an allergy that this version doesn't know.
    private var leoNotRead: MemberSummary {
        MemberSummary(id: leo.id, name: "Leo", age: .y, position: 1, allergies: nil, isVegetarian: false)
    }

    init() {
        app = AppModel(auth: auth, households: households, defaults: UserDefaults(suiteName: suite)!)
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// Waits for what another task does. Bounded, so a model that never does it fails the test.
    private func eventually(_ condition: () async -> Bool) async {
        for _ in 0..<2000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out")
    }

    /// The household that the family is in, with this person as the signed-in adult.
    private func ours(me: MemberSummary?) -> HouseholdSummary {
        HouseholdSummary(id: ourID, name: "Our family", memberCount: 2, myMemberID: me?.id)
    }

    private func timesRead() async -> Int {
        await households.calls.count { $0 == .members }
    }

    /// The model for an adult on the tabs, who is `me` in a family of these people.
    private func model(_ people: [MemberSummary], me: MemberSummary?) async -> FamilyModel {
        await households.set(members: people)
        await households.set(household: ours(me: me))
        let app = app
        Task { await app.start() }
        auth.send(true)
        await eventually { app.phase == .ready }
        return FamilyModel(app: app)
    }

    // MARK: Reading them

    @Test func nobodyIsKnownUntilTheyAreRead() async {
        let model = await model([sam, leo], me: sam)
        #expect(model.state == .loading)
        #expect(model.note == nil)
        await model.load()
        #expect(model.state == .loaded([sam, leo]))
        #expect(model.note == nil)
        #expect(model.isMe(sam) && !model.isMe(leo))
    }

    @Test func aFailedFirstReadSaysWhyAndCanBeTriedAgain() async {
        let model = await model([sam, leo], me: sam)
        await households.fail(action: ServiceError.offline)
        await model.load()
        #expect(model.state == .failed(ServiceError.offline.message))
        #expect(model.note == nil)

        await households.fail(action: nil)
        await model.load()
        #expect(model.state == .loaded([sam, leo]))
        #expect(model.note == nil)
    }

    @Test func aFailedLaterReadKeepsThePeopleAndSaysSo() async {
        let model = await model([sam, leo], me: sam)
        await model.load()
        await households.fail(action: ServiceError.offline)
        await model.load()
        #expect(model.state == .loaded([sam, leo]))
        #expect(model.note == .notChecked)
        #expect(app.phase == .ready)

        await households.fail(action: nil)
        await model.load()
        #expect(model.note == nil)
    }

    @Test func thePeopleStayWhileTheyAreReadAgain() async {
        let model = await model([sam, leo], me: sam)
        await model.load()
        await households.hold()
        let again = Task { await model.load() }
        await eventually { model.isReading }
        await eventually { await timesRead() == 2 }
        #expect(model.state == .loaded([sam, leo]))
        await households.stopHolding()
        await again.value
        #expect(!model.isReading)
    }

    /// The answer that is on its way can be from before the app was put away, without an allergy that
    /// was added since. However many ask, one more read is enough, and they all wait for it.
    @Test func askingWhileAReadIsOutHasAFreshOneFollow() async {
        let leoWithTwo = member("Leo", age: .y, position: 1, allergies: [.nuts, .soy])
        let model = await model([sam, leo], me: sam)
        await households.hold()
        var back = 0
        var asked: [Task<Void, Never>] = []
        func ask() {
            asked.append(Task {
                await model.load()
                back += 1
            })
        }
        ask()
        await eventually { await timesRead() == 1 }
        ask()
        ask()
        // Long enough for them to have read, had they been going to.
        try? await Task.sleep(for: .milliseconds(30))
        #expect(await timesRead() == 1)

        // The first answers: the people, and then the household.
        let held = await households.heldCurrent
        await households.release()
        await eventually { await households.heldCurrent == held + 1 }
        await households.resolveCurrent(held, with: .success(ours(me: sam)))
        await eventually { await timesRead() == 2 }
        #expect(model.state == .loaded([sam, leo]))
        #expect(model.isReading)
        #expect(back == 0)

        await households.set(members: [sam, leoWithTwo])
        await households.stopHolding()
        for task in asked { await task.value }
        #expect(model.state == .loaded([sam, leoWithTwo]))
        #expect(await timesRead() == 2)
        #expect(!model.isReading)
    }

    /// The page can go, or a pull down end, before the answer comes. It is still the answer.
    @Test func aReadOutlivesWhoeverAskedForIt() async {
        let model = await model([sam, leo], me: sam)
        await households.hold()
        let asked = Task { await model.load() }
        await eventually { await households.calls.last == .members }
        asked.cancel()
        await households.stopHolding()
        await asked.value
        #expect(model.state == .loaded([sam, leo]))
    }

    // MARK: The household along with them

    @Test func aHouseholdThatCouldNotBeReadAgainIsNotChecked() async {
        let model = await model([sam, leo], me: sam)
        await model.load()
        await households.fail(current: ServiceError.offline)
        await model.load()
        #expect(model.state == .loaded([sam, leo]))
        #expect(model.note == .notChecked)

        await households.fail(current: nil)
        await model.load()
        #expect(model.note == nil)
    }

    /// Moved on another device. Whoever was read may be in either, so they are read once more.
    @Test func anotherHouseholdsPeopleAreReadAgain() async {
        let ivy = member("Ivy")
        let model = await model([sam, leo], me: sam)
        await model.load()
        let theirs = summary(memberCount: 1, myMemberID: ivy.id)
        await households.set(household: theirs)
        await households.set(members: [ivy])
        await households.hold()
        let load = Task { await model.load() }
        await eventually { await timesRead() == 2 }
        let held = await households.heldCurrent
        await households.release()
        await eventually { await households.heldCurrent == held + 1 }
        await households.resolveCurrent(held, with: .success(theirs))
        await eventually { await timesRead() == 3 }
        // Neither the old people nor these, until it is sure.
        #expect(model.state == .loading)
        #expect(model.note == nil)
        await households.stopHolding()
        await load.value
        #expect(model.state == .loaded([ivy]))
        #expect(model.isMe(ivy))
        #expect(await timesRead() == 3)
    }

    /// Whatever it was that read the household.
    @Test func nobodyIsShownUnderAnotherHousehold() async {
        let model = await model([sam, leo], me: sam)
        await model.load()
        await households.set(household: summary(memberCount: 1))
        await app.refresh()
        #expect(model.state == .loading)
        await households.fail(action: ServiceError.offline)
        await model.load()
        #expect(model.state == .failed(ServiceError.offline.message))
    }

    // MARK: When this is not the screen to be on

    @Test func beingSignedOutSignsOut() async {
        let model = await model([sam, leo], me: sam)
        await model.load()
        await households.fail(action: ServiceError.notSignedIn)
        await households.fail(current: ServiceError.notSignedIn)
        await model.load()
        #expect(app.phase == .signedOut)
    }

    /// Out of the household on another device, nobody in it can be seen. That is no family of nobody.
    @Test func seeingNobodyReadsTheHouseholdAgain() async {
        let model = await model([sam, leo], me: sam)
        await model.load()
        await households.set(members: [])
        await households.set(household: nil)
        await model.load()
        #expect(app.phase == .needsHousehold)
        #expect(model.state == .loaded([sam, leo]))
    }

    @Test func nobodyIsNeverShownAsTheFamily() async {
        let model = await model([], me: nil)
        await model.load()
        #expect(app.phase == .ready)
        #expect(model.state == .failed("Something went wrong. Try again."))
    }

    // MARK: Gone while a read is out

    enum WayOff: CaseIterable { case leave, signOut }
    /// They are read one after the other.
    enum Out: CaseIterable { case people, household }

    private func goAway(_ way: WayOff) async throws {
        switch way {
        case .leave:
            let leave = Task { try await app.leaveHousehold() }
            await eventually { await households.calls.last == .leave }
            await households.set(household: nil)
            await households.releaseLast()
            try await leave.value
            #expect(app.phase == .needsHousehold)
        case .signOut:
            try await app.signOutByChoice()
            #expect(app.phase == .signedOut)
        }
    }

    /// The answer comes when there is no page to show it on. It does not bring the household back, and no
    /// other read follows it.
    @Test(arguments: WayOff.allCases, Out.allCases)
    func anAnswerAfterTheyHaveGoneChangesNothing(way: WayOff, out: Out) async throws {
        let model = await model([sam, leo], me: sam)
        await households.hold()
        let read = Task { await model.load() }
        await eventually { await timesRead() == 1 }
        let held = await households.heldCurrent
        if out == .household {
            await households.release()
            await eventually { await households.heldCurrent == held + 1 }
        }
        try await goAway(way)
        let phase = app.phase

        // From before they went.
        if out == .household { await households.resolveCurrent(held, with: .success(ours(me: sam))) }
        await households.stopHolding()
        await read.value
        #expect(app.phase == phase)
        #expect(app.householdID == nil)
        #expect(!model.isReading)
        #expect(await timesRead() == 1)
    }

    /// Nor are they shown to whoever is here next: the same adult in another household, or another adult.
    @Test(arguments: WayOff.allCases)
    func nobodyTheyLeftIsShownInTheNextHousehold(way: WayOff) async throws {
        let ivy = member("Ivy")
        let model = await model([sam, leo], me: sam)
        await households.hold()
        let read = Task { await model.load() }
        await eventually { await timesRead() == 1 }
        try await goAway(way)

        let theirs = summary(memberCount: 1, myMemberID: ivy.id)
        await households.set(household: theirs)
        let held = await households.heldCurrent
        if way == .signOut { auth.send(true) } else { Task { await app.refresh() } }
        await eventually { await households.heldCurrent == held + 1 }
        await households.resolveCurrent(held, with: .success(theirs))
        await eventually { app.phase == .ready }

        // The people they left.
        await households.release()
        await eventually { await households.heldCurrent == held + 2 }
        #expect(model.state == .loading)
        await households.set(members: [ivy])
        await households.stopHolding()
        await read.value
        #expect(model.state == .loaded([ivy]))
        #expect(model.isMe(ivy))
        #expect(app.phase == .ready)
    }

    // MARK: The note

    @Test func anAllergyThisVersionDoesNotKnowIsSaid() async {
        let model = await model([sam, leoNotRead], me: sam)
        await model.load()
        #expect(model.note == .allergiesNotRead)

        await households.set(members: [sam, leo])
        await model.load()
        #expect(model.note == nil)
    }

    @Test func whoIsYouIsAskedUntilItIsKnown() async {
        let model = await model([sam, leo], me: nil)
        await model.load()
        #expect(model.note == .whichIsYou)

        await households.set(household: ours(me: sam))
        await app.refresh()
        #expect(model.note == nil)
    }

    /// Said on another device. Reading the family again is enough to know it here.
    @Test func whoIsYouIsReadWithTheFamily() async {
        let model = await model([sam, leo], me: nil)
        await model.load()
        #expect(model.note == .whichIsYou)
        await households.set(household: ours(me: sam))
        await model.load()
        #expect(model.note == nil)
        #expect(model.isMe(sam))
    }

    @Test func whoIsYouIsNotAskedWithNoAdultToChoose() async {
        let model = await model([leo], me: nil)
        await model.load()
        #expect(model.note == nil)
    }

    @Test func onlyTheFirstThatAppliesIsSaid() async {
        let model = await model([sam, leoNotRead], me: nil)
        await model.load()
        await households.fail(action: ServiceError.offline)
        await model.load()
        #expect(model.note == .allergiesNotRead)

        await households.fail(action: nil)
        await households.set(members: [sam, leo])
        await model.load()
        #expect(model.note == .whichIsYou)
        await households.fail(action: ServiceError.offline)
        await model.load()
        #expect(model.note == .notChecked)
    }
}
