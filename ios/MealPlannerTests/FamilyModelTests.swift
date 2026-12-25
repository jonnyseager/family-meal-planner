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

    /// The model for an adult on the tabs, who is `me` in a family of these people.
    private func model(_ people: [MemberSummary], me: MemberSummary?) async -> FamilyModel {
        await households.set(members: people)
        await households.set(household: summary(memberCount: 2, myMemberID: me?.id))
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
        await eventually { await households.calls.count { $0 == .members } == 2 }
        #expect(model.state == .loaded([sam, leo]))
        await households.release()
        await again.value
        #expect(!model.isReading)
    }

    @Test func aSecondReadJoinsTheFirst() async {
        let model = await model([sam, leo], me: sam)
        await households.hold()
        let first = Task { await model.load() }
        await eventually { await households.calls.last == .members }
        var secondIsBack = false
        let second = Task {
            await model.load()
            secondIsBack = true
        }
        // Long enough for it to have asked, had it been going to.
        try? await Task.sleep(for: .milliseconds(30))
        #expect(!secondIsBack)
        await households.release()
        await first.value
        await second.value
        #expect(model.state == .loaded([sam, leo]))
        #expect(await households.calls.count { $0 == .members } == 1)
    }

    /// The page can go, or a pull down end, before the answer comes. It is still the answer.
    @Test func aReadOutlivesWhoeverAskedForIt() async {
        let model = await model([sam, leo], me: sam)
        await households.hold()
        let asked = Task { await model.load() }
        await eventually { await households.calls.last == .members }
        asked.cancel()
        await households.release()
        await asked.value
        #expect(model.state == .loaded([sam, leo]))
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

        await households.set(household: summary(memberCount: 2, myMemberID: sam.id))
        await app.refresh()
        #expect(model.note == nil)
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
