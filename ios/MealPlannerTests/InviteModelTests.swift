import Foundation
import Testing
@testable import MealPlanner

/// The invite, what is sent, and when a code is made.
// The time limit is there so that something that never answers fails a test instead of hanging the run.
@Suite(.timeLimit(.minutes(1)))
@MainActor
final class InviteModelTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "InviteModelTests-\(UUID())"
    private let app: AppModel
    private let model: InviteModel
    private let old = Invite(code: "K7M2PQ", expiresAt: .distantFuture)
    private let new = Invite(code: "W4XR8T", expiresAt: .distantFuture)
    private let offline = "You're offline. Check your connection and try again."

    init() {
        app = AppModel(auth: auth, households: households, defaults: UserDefaults(suiteName: suite)!)
        model = InviteModel(app: app)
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

    /// Lets anything already started finish, before saying that nothing happened.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(30))
    }

    private func timesAsked(_ call: FakeHouseholds.Call) async -> Int {
        await households.calls.count { $0 == call }
    }

    // MARK: What is sent

    private let utc = TimeZone(identifier: "UTC")!
    private let london = TimeZone(identifier: "Europe/London")!

    private func invite(_ code: String = "K7M2PQ", until date: String) throws -> Invite {
        Invite(code: code, expiresAt: try Date(date, strategy: .iso8601))
    }

    @Test func theMessageIsWordForWord() throws {
        let message = inviteMessage(try invite(until: "2026-12-31T18:30:00Z"), in: london)
        #expect(message == """
        Join our household on Meal Planner with the code K7M2PQ. It works until Thursday 31 December.

        If you have the app, this link opens it: mealplanner://join/K7M2PQ
        """)
        #expect(!message.contains("\u{2014}") && !message.contains("\u{2013}"))
    }

    /// Pasted whole into the box for a code, whatever day it is. "Sunday" and "August" are six letters
    /// that a code can have.
    @Test(arguments: ["K7M2PQ", "ABCDEF"], ["2026-12-31T18:30:00Z", "2027-08-01T12:00:00Z", "2027-08-05T12:00:00Z"])
    func theCodeIsFoundInTheMessage(code: String, date: String) throws {
        let message = inviteMessage(try invite(code, until: date), in: london)
        #expect(InviteCode.amongWords(message) == code)
        let link = try #require(message.split(separator: " ").last.flatMap { URL(string: String($0)) })
        #expect(InviteCode.fromURL(link) == code)
    }

    @Test func theLastDayIsWhereThePhoneIs() throws {
        // Half past midnight on New Year's Day in London, and still the evening before in New York.
        let invite = try invite(until: "2027-01-01T00:30:00Z")
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        #expect(lastDay(of: invite, in: london) == "Friday 1 January")
        #expect(lastDay(of: invite, in: newYork) == "Thursday 31 December")
        #expect(inviteMessage(invite, in: newYork).contains("It works until Thursday 31 December."))
        // In summer an hour ahead of UTC.
        let summer = try self.invite(until: "2027-06-30T23:10:00Z")
        #expect(lastDay(of: summer, in: utc) == "Wednesday 30 June")
        #expect(lastDay(of: summer, in: london) == "Thursday 1 July")
    }

    // MARK: Opening it

    @Test func openingReadsAndNeverMakes() async {
        #expect(model.state == .reading)
        await model.open()
        #expect(model.state == .noCode)
        #expect(await households.calls == [.currentInvite])
        await model.open()
        #expect(await households.calls == [.currentInvite, .currentInvite])
    }

    @Test func openingAgainShowsTheSameCode() async {
        await model.open()
        await model.make()
        #expect(model.state == .code(old))
        await model.open()
        #expect(model.state == .code(old))
        #expect(await timesAsked(.makeInvite) == 1)
    }

    /// Until the server has said that there is none, there may be one in someone's messages.
    @Test func nothingIsMadeBeforeItHasBeenRead() async {
        await model.make()
        #expect(await households.calls.isEmpty)
        await households.hold()
        let open = Task { await model.open() }
        await eventually { await households.calls == [.currentInvite] }
        #expect(model.state == .reading)
        await model.make()
        #expect(await timesAsked(.makeInvite) == 0)
        await households.release()
        await open.value
        #expect(model.state == .noCode)
    }

    @Test func theCodeFromLastTimeIsReadAgain() async {
        await households.set(invite: old)
        await model.open()
        #expect(model.state == .code(old))
        // Another adult has made one since.
        await households.set(invite: new)
        await households.hold()
        let open = Task { await model.open() }
        await eventually { await timesAsked(.currentInvite) == 2 }
        #expect(model.state == .reading)
        await households.release()
        await open.value
        #expect(model.state == .code(new))
    }

    @Test func aFailedReadCanBeTriedAgain() async {
        await households.set(invite: old)
        await households.fail(.currentInvite, with: ServiceError.offline)
        await model.open()
        #expect(model.state == .unreadable(offline))
        // It is not known that there is none.
        await model.make()
        #expect(await timesAsked(.makeInvite) == 0)

        await households.fail(.currentInvite, with: nil)
        await model.read()
        #expect(model.state == .code(old))
        #expect(model.error == nil)
    }

    /// Closed before the answer came. There is nothing to say about it.
    @Test func aReadThatIsCancelledSaysNothing() async {
        await households.fail(.currentInvite, with: CancellationError())
        await model.open()
        #expect(model.state == .reading)
        #expect(!model.isReading)
    }

    @Test func onlyTheNewestReadCounts() async {
        await households.set(invite: old)
        await households.hold()
        let first = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 1 }
        let second = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 2 }
        await households.releaseFirst()
        await first.value
        #expect(model.state == .reading)
        #expect(model.isReading)
        await households.set(invite: new)
        await households.release()
        await second.value
        #expect(model.state == .code(new))
        #expect(!model.isReading)
    }

    // MARK: Checking again when there was none

    /// There was none when it was last read, and the app has been away since. It is being read again, and
    /// has not answered.
    private func checkingAgain() async -> Task<Void, Never> {
        await model.open()
        #expect(model.state == .noCode)
        await households.hold()
        let read = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 2 }
        return read
    }

    /// Another adult has made one meanwhile and sent it. Making one here would stop it.
    @Test func nothingIsMadeWhileItIsReadAgain() async {
        let read = await checkingAgain()
        await households.set(invite: new)
        let tap = Task { await model.make() }
        await settle()
        #expect(await timesAsked(.makeInvite) == 0)
        #expect(model.isReading && !model.isMaking)
        await households.release()
        await read.value
        await tap.value
        #expect(model.state == .code(new))
        #expect(model.error == nil)
        #expect(await timesAsked(.makeInvite) == 0)
    }

    @Test func nothingIsMadeWhileReadingItAgainFails() async {
        let read = await checkingAgain()
        let tap = Task { await model.make() }
        await settle()
        await households.fail(.currentInvite, with: ServiceError.offline)
        await households.release()
        await read.value
        await tap.value
        #expect(model.state == .unreadable(offline))
        #expect(await timesAsked(.makeInvite) == 0)
    }

    /// One from before the app was put away can take a minute to fail. It holds nothing up, as its answer
    /// would not count.
    @Test func onlyTheNewestReadIsWaitedFor() async {
        let first = await checkingAgain()
        let second = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 3 }
        await households.releaseLast()
        await second.value
        #expect(model.state == .noCode)
        #expect(!model.isReading)
        let make = Task { await model.make() }
        await eventually { await timesAsked(.currentInvite) == 4 }
        // The check before it is made, and not the read, which has waited longer.
        await households.releaseLast()
        await eventually { await timesAsked(.makeInvite) == 1 }
        await households.release()
        await first.value
        await make.value
        #expect(model.state == .code(old))
    }

    // MARK: Making one

    @Test func makingANewOneReplacesIt() async {
        await households.set(invite: old)
        await model.open()
        await model.make()
        #expect(model.state == .code(new))
        #expect(model.error == nil)
        #expect(await timesAsked(.makeInvite) == 1)
    }

    @Test func twoTapsMakeOneCode() async {
        await model.open()
        await households.hold()
        let taps = (0..<2).map { _ in Task { await model.make() } }
        await eventually { await timesAsked(.currentInvite) == 2 }
        await settle()
        #expect(model.isMaking)
        #expect(await households.calls == [.currentInvite, .currentInvite])
        await households.release()
        await eventually { await timesAsked(.makeInvite) == 1 }
        await settle()
        #expect(model.isMaking)
        await households.release()
        for tap in taps { await tap.value }
        #expect(await households.calls == [.currentInvite, .currentInvite, .makeInvite])
        #expect(model.state == .code(old))
        #expect(!model.isMaking)
    }

    /// The sheet can be left open for hours, and another adult may have made one and sent it since. Making
    /// one now would stop it.
    @Test func aCodeMadeByAnotherAdultIsShownAndNoneIsMade() async {
        await model.open()
        #expect(model.state == .noCode)
        await households.set(invite: new)
        await model.make()
        #expect(model.state == .code(new))
        #expect(model.error == nil)
        #expect(!model.isMaking)
        #expect(await households.calls == [.currentInvite, .currentInvite])

        // Now that it has been seen, a new one is made when asked for, without checking first.
        await model.make()
        #expect(await households.calls == [.currentInvite, .currentInvite, .makeInvite])
        #expect(model.state != .code(new))
    }

    @Test func nothingIsMadeWhenItCannotBeCheckedFirst() async {
        await model.open()
        await households.fail(.currentInvite, with: ServiceError.offline)
        await model.make()
        #expect(model.state == .unreadable(offline))
        #expect(!model.isMaking)
        #expect(await households.calls == [.currentInvite, .currentInvite])

        await households.fail(.currentInvite, with: nil)
        await model.read()
        #expect(model.state == .noCode)
        #expect(model.error == nil)
        await model.make()
        #expect(model.state == .code(old))
    }

    /// The sheet is closed while it is being made, and opened again.
    @Test func makingGoesOnWithoutTheSheet() async {
        await households.set(invite: old)
        await model.open()
        await households.hold()
        let tap = Task { await model.make() }
        await eventually { model.isMaking }
        tap.cancel()
        let open = Task { await model.open() }
        await settle()
        // Read now, it would be the one that is about to stop.
        #expect(await timesAsked(.currentInvite) == 1)
        await households.release()
        await open.value
        #expect(model.state == .code(new))
        #expect(await timesAsked(.makeInvite) == 1)
    }

    /// A read that was out already answers after the new code has come: with the old one, which has just
    /// been stopped, or with a failure.
    @Test(arguments: [false, true])
    func aReadFromBeforeDoesNotReplaceTheNewOne(fails: Bool) async {
        await households.set(invite: old)
        await model.open()
        await households.hold()
        let read = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 2 }
        let make = Task { await model.make() }
        await eventually { await timesAsked(.makeInvite) == 1 }
        // The new code, and not the read, which has waited longer.
        await households.releaseLast()
        await make.value
        #expect(model.state == .code(new))
        #expect(!model.isReading)

        await households.set(invite: old)
        if fails { await households.fail(.currentInvite, with: ServiceError.offline) }
        await households.release()
        await read.value
        #expect(model.state == .code(new))
        #expect(!model.isReading)
    }

    // MARK: When making one fails

    @Test func aFailedNewCodeKeepsTheOldOne() async {
        await households.set(invite: old)
        await model.open()
        await households.fail(.makeInvite, with: ServiceError.offline)
        await model.make()
        #expect(model.state == .code(old))
        #expect(model.error == offline)
        #expect(await households.calls == [.currentInvite, .makeInvite, .currentInvite])

        await households.fail(.makeInvite, with: nil)
        await model.make()
        #expect(model.state == .code(new))
        #expect(model.error == nil)
    }

    /// The new one was made, and the reply was lost.
    @Test func aNewCodeMadeAfterAllIsShown() async {
        await households.set(invite: old)
        await model.open()
        await households.fail(.makeInvite, with: ServiceError.offline)
        await households.set(invite: new)
        await model.make()
        #expect(model.state == .code(new))
        #expect(model.error == nil)
    }

    @Test func aFailedFirstCodeCanBeTriedAgain() async {
        await model.open()
        await households.fail(.makeInvite, with: ServiceError.offline)
        await model.make()
        #expect(model.state == .noCode)
        #expect(model.error == offline)
        await households.fail(.makeInvite, with: nil)
        await model.make()
        #expect(model.state == .code(old))
        #expect(model.error == nil)
    }

    /// The old one has been stopped or used, and there is no new one.
    @Test func aFailedNewCodeCanLeaveNone() async {
        await households.set(invite: old)
        await model.open()
        await households.fail(.makeInvite, with: ServiceError.offline)
        await households.set(invite: nil)
        await model.make()
        #expect(model.state == .noCode)
        #expect(model.error == offline)
    }

    /// Nobody knows which code works, so the old one is not shown as good.
    @Test func aFailedNewCodeThatCannotBeCheckedShowsNone() async {
        await households.set(invite: old)
        await model.open()
        await households.fail(action: ServiceError.offline)
        await model.make()
        #expect(model.state == .unreadable(offline))
        await model.make()
        #expect(await timesAsked(.makeInvite) == 1)

        // Read again, it turns out to be the old one, and that there is no new one is still so.
        await households.fail(action: nil)
        await model.read()
        #expect(model.state == .code(old))
        #expect(model.error == offline)
    }

    // MARK: A failure that may mean they are out

    /// Signed in, in a household.
    private func signIn() async {
        await households.set(household: summary(memberCount: 2))
        let app = app
        Task { await app.start() }
        auth.send(true)
        await eventually { app.phase == .ready }
        #expect(await timesAsked(.current) == 1)
    }

    enum Asking: CaseIterable { case opening, checking, making, checkingAfterwards }

    /// Out of the household on another device, or signed out, nothing about codes can work. With no
    /// connection that can't be found out either.
    @Test(arguments: Asking.allCases, [ServiceError.unexpected("no household"), .offline])
    func aFailureReadsTheHouseholdAgainUnlessOffline(asking: Asking, failure: ServiceError) async {
        await signIn()
        if asking == .making || asking == .checkingAfterwards { await households.set(invite: old) }
        if asking != .opening { await model.open() }
        switch asking {
        case .opening, .checking: await households.fail(.currentInvite, with: failure)
        case .making: await households.fail(.makeInvite, with: failure)
        case .checkingAfterwards: await households.fail(action: failure)
        }
        if asking == .opening { await model.open() } else { await model.make() }
        #expect(await timesAsked(.current) == (failure == .offline ? 1 : 2))
        #expect(model.state == (asking == .making ? .code(old) : .unreadable(failure.message)))
        #expect(model.error == (asking == .making ? failure.message : nil))
        #expect(!model.isMaking && !model.isReading)
    }

    @Test func aFailureTakesThemToTheRightScreenWhenTheyAreOut() async {
        await signIn()
        await households.set(household: nil)
        await households.fail(.currentInvite, with: ServiceError.unexpected("no household"))
        await model.open()
        #expect(app.phase == .needsHousehold)
    }

    /// Read again meanwhile, with an answer. The one that failed says nothing after that.
    @Test func aFailedReadSaysNothingOnceANewerOneHasAnswered() async {
        await signIn()
        await households.set(invite: old)
        await households.fail(.currentInvite, with: ServiceError.unexpected("no household"))
        await households.hold()
        let first = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 1 }
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.fail(.currentInvite, with: nil)
        let second = Task { await model.read() }
        await eventually { await timesAsked(.currentInvite) == 2 }
        await households.release()
        await second.value
        #expect(model.state == .code(old))
        await households.resolveCurrent(0, with: .success(summary(memberCount: 2)))
        await first.value
        #expect(model.state == .code(old))
    }

    @Test func openingAgainForgetsWhatFailed() async {
        await households.set(invite: old)
        await model.open()
        await households.fail(.makeInvite, with: ServiceError.offline)
        await model.make()
        #expect(model.error != nil)
        await model.open()
        #expect(model.state == .code(old))
        #expect(model.error == nil)
    }
}
