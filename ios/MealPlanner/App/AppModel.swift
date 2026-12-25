import Foundation
import Observation

/// Follows the session and the household, and says which phase the app is in.
@Observable @MainActor
final class AppModel {
    private(set) var phase = AppPhase.loading
    /// From an invite link, until the join screen takes it or it turns out not to be needed.
    var pendingInviteCode: String?
    /// This adult has just joined a household and may say which person they are.
    var joinedThisSession = false {
        didSet { updatePhase() }
    }
    /// An invite link was opened by someone who is in a household already.
    var showsAlreadyInHousehold = false
    /// Why the household could not be read last time. Nil once it has been.
    private(set) var loadError: String?
    var isRefreshing: Bool { refreshesRunning > 0 }
    /// Nil when they are in none, and until it has been read.
    var householdID: UUID? { household?.id }
    /// The person in the family who is the signed-in adult, if they have said.
    var myMemberID: UUID? { household?.myMemberID }
    /// Goes up at each sign-out, so that work begun before one can tell.
    private(set) var signOutCount = 0

    let auth: AuthServicing
    let households: HouseholdServicing
    let defaults: UserDefaults
    private static let noticeKey = "setupNotice.v1"
    /// Owed until OK is tapped, so it is kept on the phone.
    private(set) var setupNotice: SetupNotice? {
        didSet {
            if let setupNotice {
                defaults.set(setupNotice.rawValue, forKey: Self.noticeKey)
            } else {
                defaults.removeObject(forKey: Self.noticeKey)
            }
        }
    }

    private var signedIn: Bool?
    private var household: HouseholdSummary?
    /// Whether `household` is an answer. Until it is, nil does not mean there is no household.
    private var isLoaded = false
    private var refreshesRunning = 0
    /// Only the newest refresh may change anything.
    private var latestRefresh = 0
    private var newestRead: Task<Bool, Never>?
    /// The adult has asked to sign out, and the session has not ended yet.
    private var isSigningOutByChoice = false
    /// The leave this session is waiting for.
    private var leaving: Task<Void, any Error>?

    init(auth: AuthServicing, households: HouseholdServicing, defaults: UserDefaults = .standard) {
        self.auth = auth
        self.households = households
        self.defaults = defaults
        setupNotice = defaults.string(forKey: Self.noticeKey).flatMap(SetupNotice.init)
    }

    /// The notice to say now. Each belongs over one screen, and waits for the other alert.
    var visibleSetupNotice: SetupNotice? {
        guard !showsAlreadyInHousehold else { return nil }
        return switch setupNotice {
        case .alreadySetUp where phase == .ready: .alreadySetUp
        case .signedOut where phase == .signedOut: .signedOut
        default: nil
        }
    }

    func dismissSetupNotice() {
        setupNotice = nil
    }

    /// The server took the draft, so nothing unsent is lost. A refresh that saw the new family
    /// before the reply arrived will have owed a notice, which is withdrawn.
    func setupWasSaved() {
        clearSetup()
    }

    /// Runs for as long as the app does.
    func start() async {
        for await isSignedIn in auth.sessionChanges {
            guard isSignedIn else {
                signOut()
                continue
            }
            signedIn = true
            updatePhase()
            // Not waited for: a slow answer must not hold up a sign-out.
            Task { await refresh() }
        }
    }

    /// Asks which household this adult is in. A failure keeps whatever is showing. If another begins
    /// meanwhile it is waited for too, as its answer is the one that counts.
    /// - Returns: Whether the household has been read.
    @discardableResult
    func refresh() async -> Bool {
        guard signedIn == true else { return false }
        latestRefresh += 1
        let refresh = latestRefresh
        refreshesRunning += 1
        defer { refreshesRunning -= 1 }
        var read = Task { await readHousehold(for: refresh) }
        newestRead = read
        var isRead = await read.value
        while let newest = newestRead, newest != read {
            read = newest
            isRead = await read.value
        }
        return isRead
    }

    private func readHousehold(for refresh: Int) async -> Bool {
        do {
            let answer = try await households.current()
            guard refresh == latestRefresh else { return false }
            household = answer
            isLoaded = true
            loadError = nil
            updatePhase()
            return true
        } catch is CancellationError {
            // Nothing went wrong.
        } catch {
            guard refresh == latestRefresh else { return false }
            let failure = ServiceError.from(error)
            if failure == .notSignedIn {
                signOut()
            } else {
                loadError = failure.message
            }
        }
        return false
    }

    /// An unusable link does nothing.
    func handle(url: URL) {
        guard let code = InviteCode.fromURL(url) else { return }
        pendingInviteCode = code
        dropUnneededCode()
    }

    /// Takes this adult out of the household. They chose to go, so what they had answered goes too
    /// and nothing is said about it. If it fails, nothing has changed.
    ///
    /// One at a time: a second call while one is waiting sends nothing. It joins the first, so it
    /// returns or throws as that one does.
    func leaveHousehold() async throws {
        if let leaving { return try await leaving.value }
        let (left, signOutsBefore) = (household?.id, signOutCount)
        let task = Task { try await leave(left, signOutsBefore: signOutsBefore) }
        leaving = task
        try await task.value
    }

    private func leave(_ left: UUID?, signOutsBefore: Int) async throws {
        // A sign-out has already done this, and by now it may be the next session's.
        defer { if signOutCount == signOutsBefore { leaving = nil } }
        try await households.leave()
        guard signOutCount == signOutsBefore else {
            // Signed out while waiting, so what is here is not this leave's to clear. But if the same
            // adult is back, their household may have been read before they were out of it.
            await refresh()
            return
        }
        // A read can show that they are out before this reply comes. If they are in another
        // household by now, it stays, and so do the answers begun in it.
        guard household == nil || household?.id == left else { return }
        clearSetup()
        showsAlreadyInHousehold = false
        // Here too a read was first, and one begun since may be about the household they join next.
        guard household != nil else { return }
        // The answer to a read begun before now would bring the household back.
        latestRefresh += 1
        household = nil
        isLoaded = true
        loadError = nil
        joinedThisSession = false
        updatePhase()
    }

    /// Signs out because the adult asked to, so there is nothing to tell them afterwards. It throws only
    /// if they are still signed in: telling the server can fail long after the session has ended, and by
    /// then someone may have signed in again.
    func signOutByChoice() async throws {
        let signOutsBefore = signOutCount
        isSigningOutByChoice = true
        // Signing out has already done this, and by now it may be about the next session.
        defer { if signOutCount == signOutsBefore { isSigningOutByChoice = false } }
        do {
            try await auth.signOut()
        } catch {
            guard signOutCount == signOutsBefore else { return }
            throw error
        }
        // The session change has usually been here first. By now someone may have signed in again.
        if signOutCount == signOutsBefore { signOut() }
    }

    private func signOut() {
        // Launching signed out is not signing out: a link may be what opened the app.
        if signedIn == true {
            latestRefresh += 1
            signOutCount += 1
            leaving = nil
            household = nil
            isLoaded = false
            loadError = nil
            pendingInviteCode = nil
            showsAlreadyInHousehold = false
        }
        // Holds allergy data, so it goes even when the session ended while the app was closed.
        if isSigningOutByChoice {
            // Only this once: the next one may happen by itself.
            isSigningOutByChoice = false
            clearSetup()
        } else if SetupDraft.isSaved(in: defaults) || setupNotice == .alreadySetUp {
            // A family already set up is still news to someone who had not tapped OK.
            dropDraft(owing: .signedOut)
        }
        signedIn = false
        joinedThisSession = false
        updatePhase()
    }

    private func updatePhase() {
        // Signed in, the phase is unknown until the household has been read.
        phase = signedIn == true && !isLoaded
            ? .loading
            : appPhase(signedIn: signedIn, household: household, joined: joinedThisSession)
        // Setup is over, and not by this draft being sent. It holds allergy data.
        if phase == .pickMe || phase == .ready, SetupDraft.isSaved(in: defaults) { dropDraft(owing: .alreadySetUp) }
        dropUnneededCode()
    }

    /// The answers go, and nothing is owed for them.
    private func clearSetup() {
        SetupDraft.clear(from: defaults)
        setupNotice = nil
    }

    /// The one way unsent answers are thrown away without being asked to. The notice is stored
    /// first, so that closing the app in between cannot lose it.
    private func dropDraft(owing notice: SetupNotice) {
        setupNotice = notice
        SetupDraft.clear(from: defaults)
    }

    /// A code waiting for someone who turns out to be in a household is said to be no use, once.
    private func dropUnneededCode() {
        guard pendingInviteCode != nil, [.setup, .pickMe, .ready].contains(phase) else { return }
        pendingInviteCode = nil
        showsAlreadyInHousehold = true
    }
}
