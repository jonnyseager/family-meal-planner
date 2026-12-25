import Observation

/// Starting a household, or joining one with an invite code. One thing happens at a time, and signing out is
/// one of them.
@Observable @MainActor
final class CreateOrJoinModel {
    /// A call that is being waited for, and what to say about it.
    enum Progress: String {
        case creating = "Starting your household"
        case joining = "Joining"
        case loading = "Loading your household"
    }

    var code = "" {
        // Editing a refused code takes its message away. The field may write the same text again.
        didSet {
            if code != oldValue, isCodeWrong { error = nil }
        }
    }
    /// Whether the join screen is showing.
    private(set) var isJoining = false
    /// The server has put this adult in a household. Creating or joining again would be refused,
    /// so all that is left is to read it.
    private(set) var isIn = false
    /// The household was made or joined, and reading it did not move the app on. Not the same as
    /// `isIn` with nothing in hand, which a read that worked also is as the screen goes.
    private(set) var isNotRead = false
    private(set) var error: String?
    private(set) var progress: Progress?

    var isBusy: Bool { progress != nil || leaving.step != nil }
    var isSigningOut: Bool { leaving.step == .signingOut }
    /// The code on screen has been refused, or can't be one. Not so when the try failed for
    /// another reason.
    var isCodeWrong: Bool { error == ServiceError.codeDoesNotWork.message }
    /// What VoiceOver is told after create, join or retry: the refusal, or why the household
    /// that was made or joined could not be read.
    var announcement: String? { error ?? (isIn ? app.loadError : nil) }

    private let app: AppModel
    private let leaving: LeavingModel

    /// `leaving` is `RootView`'s, which shows what it asks and says.
    init(app: AppModel, leaving: LeavingModel? = nil) {
        self.app = app
        self.leaving = leaving ?? LeavingModel(app: app)
    }

    /// "Wrong account? Sign out".
    func signOut() async {
        guard !isBusy else { return }
        await leaving.signOutFromTheStart()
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
            // Already in one, perhaps because the reply to an earlier try was lost. That is as
            // good as done, so carry on as if this try had worked.
            guard failure == .alreadyInHousehold else {
                self.error = failure.message
                return
            }
        }
        // Signed out while waiting: this is no longer anyone's screen.
        guard signOutCount == app.signOutCount else { return }
        isIn = true
        app.joinedThisSession = step == .joining
        await app.refresh()
        isNotRead = app.phase == .needsHousehold
    }
}
