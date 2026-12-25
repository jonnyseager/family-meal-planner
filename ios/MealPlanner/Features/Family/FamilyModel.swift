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

    private(set) var state = State.loading
    var isReading: Bool { reading != nil }

    private let app: AppModel
    private var reading: Task<Void, Never>?
    /// The people on screen may be out of date.
    private var lastReadFailed = false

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

    /// The person who is the signed-in adult, if they have said.
    var myMemberID: MemberSummary.ID? { app.myMemberID }

    func isMe(_ member: MemberSummary) -> Bool { member.id == myMemberID }

    /// Reads them all again. A second call while one is waiting joins it. The read goes on if whoever
    /// asked has gone, as a page does, or a pull down that has ended.
    func load() async {
        if let reading { return await reading.value }
        let task = Task { await read() }
        reading = task
        await task.value
    }

    private func read() async {
        defer { reading = nil }
        do {
            let people = try await app.households.members()
            // The tabs are only for a family with people in it, so one of nobody can't be true.
            guard !people.isEmpty else { throw ServiceError.unexpected("nobody in the family") }
            state = .loaded(people)
            lastReadFailed = false
        } catch {
            let failure = ServiceError.from(error)
            // Signed out, or out of the household on another device: this is not the screen to be on.
            if failure != .offline { await app.refresh() }
            if case .loaded = state { lastReadFailed = true } else { state = .failed(failure.message) }
        }
    }
}
