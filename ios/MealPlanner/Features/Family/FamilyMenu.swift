import Observation
import SwiftUI

/// What someone is told before they leave their household. Only `othersStay` says that anything is kept.
enum LeaveWarning: Equatable {
    case onlyAdult, othersStay, unknown

    /// How many adults with an account are in it, or nil if that could not be read. There is always at
    /// least the one who is asking, so none is no answer either.
    init(adults: Int?) {
        self = switch adults {
        case 1?: .onlyAdult
        case let count? where count > 1: .othersStay
        default: .unknown
        }
    }

    var message: String {
        switch self {
        case .onlyAdult: "You're the only adult in it, so everything saved here will be deleted for good."
        case .othersStay: "The other adults keep the plan and the list. You'll need a new code to come back."
        case .unknown: "If you're the only adult in it, everything saved here will be deleted for good."
        }
    }

    var button: String { self == .onlyAdult ? "Leave and delete" : "Leave" }
}

/// Signing out and leaving the household, as chosen in the Family tab's menu, in setup or at "Set up your
/// household": what is asked first, and what is said if it fails. `RootView` has it and shows its alerts, as
/// by the time a slow one fails they may be on another tab or another screen, and as only one alert can go up
/// at a time.
@Observable @MainActor
final class LeavingModel {
    enum Alert: Equatable {
        case signOut
        case leave(LeaveWarning)
        /// Out of a household that is still to be set up, and the answers cleared.
        case goBack
        /// Signing out would clear answers that are still on the phone.
        case signOutAndClear
        /// With the reason.
        case signOutFailed(String), leaveFailed(String), goBackFailed(String)
    }

    /// What is being waited for.
    enum Step {
        case counting, leaving, goingBack, signingOut

        /// What VoiceOver says for whatever shows a spinner meanwhile.
        var label: String {
            switch self {
            case .counting: "Loading"
            case .leaving: "Leaving"
            case .goingBack: "Going back"
            case .signingOut: "Signing out"
            }
        }
    }

    /// Whose, and about which household. Nothing is said to the next person to sign in, or about a
    /// household that they are out of.
    private struct Asker: Equatable {
        let signOutCount: Int
        let household: UUID?
    }

    private struct Work: Equatable {
        let id = UUID()
        let step: Step
        let asker: Asker
    }

    private let app: AppModel
    private let patience: Duration
    private var asked: (alert: Alert, asker: Asker)?
    private var work: Work?
    /// The setup that the way back was asked for from. Its screen has it: it holds a family's allergies.
    @ObservationIgnored private weak var setup: SetupModel?

    /// `patience` is how long the number of adults is waited for.
    init(app: AppModel, patience: Duration = .seconds(5)) {
        self.app = app
        self.patience = patience
    }

    private var asker: Asker { Asker(signOutCount: app.signOutCount, household: app.householdID) }

    /// What there is to ask or say now.
    var alert: Alert? {
        guard let asked, asked.asker.signOutCount == app.signOutCount else { return nil }
        return switch asked.alert {
        case .signOut, .signOutFailed: asked.alert
        case .leave, .leaveFailed: asked.asker == asker ? asked.alert : nil
        // By now another adult may have set it up, and then nobody is going back.
        case .goBack, .goBackFailed: asked.asker == asker && app.phase == .setup ? asked.alert : nil
        case .signOutAndClear: app.phase == .needsHousehold ? asked.alert : nil
        }
    }

    /// One thing at a time.
    var step: Step? {
        guard let work, work.asker.signOutCount == app.signOutCount else { return nil }
        return work.step == .signingOut || work.asker == asker ? work.step : nil
    }

    func askToSignOut() {
        guard step == nil else { return }
        asked = (.signOut, asker)
    }

    /// Asks once it is known how many adults there are, or it has taken too long to find out.
    func askToLeave() async {
        guard step == nil else { return }
        let work = begin(.counting)
        let app = app
        let count = Task { try? await app.households.adultCount() }
        let adults = await count.value(within: patience) ?? nil
        count.cancel()
        guard end(work) else { return }
        asked = (.leave(LeaveWarning(adults: adults)), work.asker)
    }

    /// "Sign out", under either question.
    func signOut() async {
        guard alert == .signOut || alert == .signOutAndClear, step == nil else { return }
        dismiss()
        await endSession()
    }

    /// From "Set up your household". There is nothing to lose there, so it isn't asked first. But answers are
    /// kept when a household goes by itself, and then it is.
    func signOutFromTheStart() async {
        guard step == nil else { return }
        if SetupDraft.isSaved(in: app.defaults) {
            asked = (.signOutAndClear, asker)
        } else {
            await endSession()
        }
    }

    private func endSession() async {
        let work = begin(.signingOut)
        do {
            try await app.signOutByChoice()
            _ = end(work)
        } catch {
            if end(work) { asked = (.signOutFailed(ServiceError.from(error).message), work.asker) }
        }
    }

    /// Goes by whether they are out of it, and not by what came back. The reply can be lost, and a leave
    /// joins one that is out already, which may have been about an earlier household.
    func leave() async {
        guard case .leave = alert, step == nil else { return }
        dismiss()
        let work = begin(.leaving)
        var why = ServiceError.unexpected("still in the household")
        do {
            try await app.leaveHousehold()
        } catch {
            why = ServiceError.from(error)
            let app = app
            _ = await Task { await app.refresh() }.value(within: patience)
        }
        // If it turns out later that they are out, `alert` stops saying this.
        if end(work) { asked = (.leaveFailed(why.message), work.asker) }
    }

    /// "Back", where there is no step before.
    func askToGoBack(from setup: SetupModel) {
        guard step == nil, setup.canLeave else { return }
        self.setup = setup
        asked = (.goBack, asker)
    }

    /// "Clear and go back". Nothing is said once they are out of setup, whichever way that came about.
    func goBack() async {
        guard alert == .goBack, step == nil else { return }
        dismiss()
        guard let setup else { return }
        let work = begin(.goingBack)
        await setup.leaveSetup()
        if end(work), let why = setup.leaveError { asked = (.goBackFailed(why), work.asker) }
    }

    /// Answered with "Cancel" or "OK".
    func dismiss() {
        asked = nil
    }

    /// The app has been put away. The others may have left by the time it is back, so whether they stay
    /// is asked again. So is whether to clear what they have answered, long after they tapped "Back".
    func putAway() {
        switch asked?.alert {
        case .leave, .goBack: asked = nil
        default: break
        }
        if work?.step == .counting { work = nil }
    }

    private func begin(_ step: Step) -> Work {
        let work = Work(step: step, asker: asker)
        self.work = work
        return work
    }

    /// Whether there is still someone to tell: the same person, in the same household.
    private func end(_ work: Work) -> Bool {
        guard self.work == work else { return false }
        let isStillTheirs = step != nil
        self.work = nil
        return isStillTheirs
    }
}

/// The button at the top right of the Family tab.
struct FamilyMenu: View {
    let leaving: LeavingModel

    var body: some View {
        Menu {
            Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") {
                leaving.askToSignOut()
            }
            Button("Leave household", systemImage: "door.left.hand.open", role: .destructive) {
                Task { await leaving.askToLeave() }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.bodyText.weight(.bold))
                .foregroundStyle(Palette.ink)
                .showingProgress(leaving.step != nil)
                .frame(width: 44, height: 44)
                .background {
                    Circle()
                        .fill(Palette.card)
                        .shadow(color: Palette.shadow.opacity(0.16), radius: 6, y: 3)
                }
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(PressStyle())
        .disabled(leaving.step != nil)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel(leaving.step?.label ?? "Menu")
        .accessibilitySortPriority(ReadingOrder.menu)
    }
}

extension LeavingModel.Alert {
    var title: String {
        switch self {
        case .signOut, .signOutAndClear: "Sign out of Meal Planner on this device?"
        case .leave: "Leave this household?"
        case .signOutFailed: "We couldn't sign you out"
        case .leaveFailed: "You're still in this household"
        case .goBack: "Go back to the start?"
        case .goBackFailed: "We couldn't go back"
        }
    }

    var message: String {
        switch self {
        case .signOut: "Your family stays saved. Sign in again to see it."
        case .leave(let warning): warning.message
        case .goBack, .signOutAndClear: "The answers you've given so far will be cleared."
        case .signOutFailed(let why), .leaveFailed(let why), .goBackFailed(let why): why
        }
    }
}

/// The buttons under one of its alerts.
struct LeavingButtons: View {
    let alert: LeavingModel.Alert
    let leaving: LeavingModel

    var body: some View {
        switch alert {
        case .signOut:
            Button("Sign out") { Task { await leaving.signOut() } }
            Button("Cancel", role: .cancel) { leaving.dismiss() }
        case .leave(let warning):
            Button(warning.button, role: .destructive) { Task { await leaving.leave() } }
            Button("Cancel", role: .cancel) { leaving.dismiss() }
        case .goBack:
            Button("Clear and go back", role: .destructive) { Task { await leaving.goBack() } }
            Button("Keep going", role: .cancel) { leaving.dismiss() }
        case .signOutAndClear:
            // Red, unlike the menu's: here something is lost.
            Button("Sign out", role: .destructive) { Task { await leaving.signOut() } }
            Button("Cancel", role: .cancel) { leaving.dismiss() }
        case .signOutFailed, .leaveFailed, .goBackFailed:
            Button("OK", role: .cancel) { leaving.dismiss() }
        }
    }
}

#if DEBUG
#Preview {
    if let app = offlineModel(arguments: ["-signedIn", "familyme"]) { FamilyMenu(leaving: LeavingModel(app: app)) }
}
#endif
