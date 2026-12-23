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
    /// Goes up at each sign-out, so that work begun before one can tell.
    private(set) var signOutCount = 0

    let auth: AuthServicing
    let households: HouseholdServicing
    private let defaults: UserDefaults

    private var signedIn: Bool?
    private var household: HouseholdSummary?
    /// Whether `household` is an answer. Until it is, nil does not mean there is no household.
    private var isLoaded = false
    private var refreshesRunning = 0
    /// Only the newest refresh may change anything.
    private var latestRefresh = 0

    init(auth: AuthServicing, households: HouseholdServicing, defaults: UserDefaults = .standard) {
        self.auth = auth
        self.households = households
        self.defaults = defaults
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

    /// Asks which household this adult is in. A failure keeps whatever is showing.
    func refresh() async {
        guard signedIn == true else { return }
        latestRefresh += 1
        let refresh = latestRefresh
        refreshesRunning += 1
        defer { refreshesRunning -= 1 }
        do {
            let answer = try await households.current()
            guard refresh == latestRefresh else { return }
            household = answer
            isLoaded = true
            loadError = nil
            updatePhase()
        } catch is CancellationError {
            // Nothing went wrong.
        } catch {
            guard refresh == latestRefresh else { return }
            let failure = ServiceError.from(error)
            if failure == .notSignedIn {
                signOut()
            } else {
                loadError = failure.message
            }
        }
    }

    /// An unusable link does nothing.
    func handle(url: URL) {
        guard let code = InviteCode.fromURL(url) else { return }
        pendingInviteCode = code
        dropUnneededCode()
    }

    private func signOut() {
        // Launching signed out is not signing out: a link may be what opened the app.
        if signedIn == true {
            latestRefresh += 1
            signOutCount += 1
            household = nil
            isLoaded = false
            loadError = nil
            pendingInviteCode = nil
            showsAlreadyInHousehold = false
        }
        // Holds allergy data, so it goes even when the session ended while the app was closed.
        SetupDraft.clear(from: defaults)
        signedIn = false
        joinedThisSession = false
        updatePhase()
    }

    private func updatePhase() {
        // Signed in, the phase is unknown until the household has been read.
        phase = signedIn == true && !isLoaded
            ? .loading
            : appPhase(signedIn: signedIn, household: household, joined: joinedThisSession)
        // Setup is over, however it ended. The draft holds allergy data.
        if phase == .pickMe || phase == .ready { SetupDraft.clear(from: defaults) }
        dropUnneededCode()
    }

    /// A code waiting for someone who turns out to be in a household is said to be no use, once.
    private func dropUnneededCode() {
        guard pendingInviteCode != nil, [.setup, .pickMe, .ready].contains(phase) else { return }
        pendingInviteCode = nil
        showsAlreadyInHousehold = true
    }
}
