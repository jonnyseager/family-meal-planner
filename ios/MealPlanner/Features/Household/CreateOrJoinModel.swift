import Observation

/// Starting a household, or joining one with an invite code. One thing happens at a time.
@Observable @MainActor
final class CreateOrJoinModel {
    /// A call that is being waited for, and what to say about it.
    enum Progress: String {
        case creating = "Starting your household"
        case joining = "Joining"
        case loading = "Loading your household"
    }

    var code = ""
    /// Whether the join screen is showing.
    private(set) var isJoining = false
    /// The server has put this adult in a household. Creating or joining again would be refused,
    /// so all that is left is to read it.
    private(set) var isIn = false
    private(set) var error: String?
    private(set) var progress: Progress?

    var isBusy: Bool { progress != nil }

    private let app: AppModel

    init(app: AppModel) {
        self.app = app
    }

    func showJoin() {
        guard !isBusy else { return }
        error = nil
        isJoining = true
    }

    func showChoices() {
        guard !isBusy else { return }
        error = nil
        isJoining = false
    }

    /// Opens the join screen with the code from an invite link. While something is in hand the
    /// code stays where it is.
    func takePendingCode() {
        guard !isBusy, !isIn, let pending = app.pendingInviteCode else { return }
        code = pending
        app.pendingInviteCode = nil
        showJoin()
    }

    func create() async {
        await enter(.creating) { try await $0.create() }
    }

    func join() async {
        guard !isBusy, !isIn else { return }
        guard let code = InviteCode.normalise(code) else {
            error = ServiceError.codeDoesNotWork.message
            return
        }
        await enter(.joining) { try await $0.join(code: code) }
    }

    /// Reads the household again after it could not be.
    func retry() async {
        guard !isBusy else { return }
        progress = .loading
        await app.refresh()
        progress = nil
    }

    private func enter(_ step: Progress, _ write: (HouseholdServicing) async throws -> Void) async {
        guard !isBusy, !isIn else { return }
        error = nil
        progress = step
        defer { progress = nil }
        let signOutCount = app.signOutCount
        do {
            try await write(app.households)
        } catch is CancellationError {
            return
        } catch {
            guard signOutCount == app.signOutCount else { return }
            let failure = ServiceError.from(error)
            self.error = failure.message
            // Already in one, perhaps from another device: go to it.
            if failure == .alreadyInHousehold { await app.refresh() }
            return
        }
        // Signed out while waiting: this is no longer anyone's screen.
        guard signOutCount == app.signOutCount else { return }
        isIn = true
        if step == .joining { app.joinedThisSession = true }
        await app.refresh()
    }
}
