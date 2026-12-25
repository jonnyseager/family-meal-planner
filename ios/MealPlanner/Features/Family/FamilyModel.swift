import Foundation
import Observation

/// Reads the people in the family, and knows the one thing there is to tell about them.
@Observable @MainActor
final class FamilyModel {
    enum State: Equatable {
        case loading
        /// They have never been read, and why.
        case failed(String)
        /// As last read. They stay when a later read fails.
        case loaded([MemberSummary])
    }

    /// What is said between the title and the table.
    enum Note: Equatable { case allergiesNotRead, notChecked, whichIsYou }

    /// Nobody, once the signed-in adult is known to be in another household than the people read last.
    var state: State {
        if case .loaded = lastRead, let now = app.householdID, now != household { return .loading }
        return lastRead
    }
    var isReading: Bool { reading != nil }

    private let app: AppModel
    private var lastRead = State.loading
    private var reading: Task<Void, Never>?
    /// Someone has asked for a read that has not begun yet.
    private var isWanted = false
    /// The people on screen may be out of date.
    private var lastReadFailed = false
    /// The one that the people read last are in.
    private var household: UUID?

    init(app: AppModel) {
        self.app = app
    }

    /// One at a time: the first that applies.
    var note: Note? {
        guard case .loaded(let people) = state else { return nil }
        if people.contains(where: { $0.allergies == nil }) { return .allergiesNotRead }
        if lastReadFailed { return .notChecked }
        if !people.contains(where: isMe), people.contains(where: { $0.age == .a }) { return .whichIsYou }
        return nil
    }

    /// The household the signed-in adult is in now.
    var householdID: UUID? { app.householdID }

    /// The person who is the signed-in adult, if they have said.
    var myMemberID: MemberSummary.ID? { app.myMemberID }

    func isMe(_ member: MemberSummary) -> Bool { member.id == myMemberID }

    /// Reads them all again, and the household along with them, so that who is "you" is as fresh. The read
    /// goes on if whoever asked has gone, as a page does, or a pull down that has ended.
    ///
    /// The answer to a read that is out already may be from before the app was put away. So asking while
    /// one is out has one more follow it, however many ask, and all of them wait for that one.
    func load() async {
        isWanted = true
        if let reading { return await reading.value }
        let task = Task {
            while isWanted {
                isWanted = false
                await read()
            }
            reading = nil
        }
        reading = task
        await task.value
    }

    private func read() async {
        let before = app.householdID
        var people: [MemberSummary] = []
        var failure: ServiceError?
        do {
            people = try await app.households.members()
            // The tabs are only for a family with people in it, so one of nobody can't be true.
            if people.isEmpty { failure = .unexpected("nobody in the family") }
        } catch {
            failure = ServiceError.from(error)
        }
        // After the people and not beside them: they are surely in this household only if it is the same
        // before and after. A failure may also be from being signed out, or out of the household on
        // another device, and then this is not the screen to be on. With no connection it would fail too.
        let isHouseholdRead = failure == .offline ? false : await app.refresh()
        if let now = app.householdID, now != before {
            // They are in another one, and these may be the people in either.
            lastRead = .loading
            isWanted = true
        } else if let failure {
            if case .loaded = state { lastReadFailed = true } else { lastRead = .failed(failure.message) }
        } else {
            // Shown even if the household could not be read, as someone may have a new allergy.
            lastRead = .loaded(people)
            household = before
            lastReadFailed = !isHouseholdRead
        }
    }
}
