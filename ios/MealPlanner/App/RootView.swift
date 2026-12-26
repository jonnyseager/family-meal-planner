import SwiftUI

/// Shows the screen for the app's phase.
struct RootView: View {
    let app: AppModel
    /// Between one alert coming down and the next going up. Tests make it long, to see who waits.
    private let alertGap: Duration
    /// Here and not on a screen of its own, which may not be in front by the time there is something to say.
    @State private var leaving: LeavingModel
    @State private var table = Table()
    /// The alert that is up. It follows `wantedAlert`.
    @State private var alert: AppAlert?
    /// When the last one was taken down.
    @State private var alertCameDown: ContinuousClock.Instant?
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppModel, leaving: LeavingModel? = nil, alertGap: Duration = .milliseconds(600)) {
        self.app = app
        self.alertGap = alertGap
        _leaving = State(initialValue: leaving ?? LeavingModel(app: app))
    }

    private enum AppAlert: Equatable {
        case alreadyInHousehold
        case setup(SetupNotice)
        case leaving(LeavingModel.Alert)
    }

    private var wantedAlert: AppAlert? {
        if app.showsAlreadyInHousehold { return .alreadyInHousehold }
        return app.visibleSetupNotice.map(AppAlert.setup) ?? leaving.alert.map(AppAlert.leaving)
    }

    private var shownNotice: SetupNotice? {
        if case .setup(let notice) = alert { notice } else { nil }
    }

    private var shownLeaving: LeavingModel.Alert? {
        if case .leaving(let alert) = alert { alert } else { nil }
    }

    var body: some View {
        ZStack {
            // One table behind all of these, so that its dishes can move from screen to screen.
            if [.loading, .signedOut, .needsHousehold, .setup, .pickMe].contains(app.phase) {
                TableBackdrop(table: table)
            }
            phaseScreen
        }
        // The tabs have a table of their own, so they fade in over this one, and out again.
        .animation(.easeInOut(duration: 0.3), value: app.phase == .ready)
        .background(Palette.background)
        .environment(table)
        // Only OK settles this one, or a notice. SwiftUI also closes an alert for reasons of its own.
        .alert("You're already in a household.", isPresented: Binding(
            get: { alert == .alreadyInHousehold },
            // Closed, by OK or not. If it has not been settled it goes up again.
            set: { if !$0, alert == .alreadyInHousehold { takeAlertDown() } }
        )) {
            Button("OK", role: .cancel) {
                takeAlertDown()
                app.showsAlreadyInHousehold = false
            }
        }
        .alert(
            shownNotice?.title ?? "",
            isPresented: Binding(
                get: { shownNotice != nil },
                // As above, if the notice is still owed.
                set: { if !$0, shownNotice != nil { takeAlertDown() } }
            ),
            presenting: shownNotice
        ) { notice in
            Button("OK", role: .cancel) {
                takeAlertDown()
                // Not if it has changed under the alert: the new one has not been read.
                if app.visibleSetupNotice == notice { app.dismissSetupNotice() }
            }
        } message: { notice in
            Text(notice.message)
        }
        .alert(
            shownLeaving?.title ?? "",
            isPresented: Binding(
                get: { shownLeaving != nil },
                // As above: still to be answered unless one of its buttons was tapped.
                set: { if !$0, shownLeaving != nil { takeAlertDown() } }
            ),
            presenting: shownLeaving
        ) { alert in
            LeavingButtons(alert: alert, leaving: leaving)
        } message: { alert in
            Text(alert.message)
        }
        .onChange(of: scenePhase) {
            if $1 == .background { leaving.putAway() }
        }
        .task(id: [wantedAlert, alert]) { await followWantedAlert() }
        .task { await app.start() }
    }

    private func takeAlertDown() {
        alert = nil
        alertCameDown = .now
    }

    /// SwiftUI loses an alert that is put up while another is still going, and then shows
    /// neither. So the old one comes down first, and the next waits until it has gone. With none
    /// just gone it goes straight up, so there is no moment to act in without having read it.
    private func followWantedAlert() async {
        guard alert != wantedAlert else { return }
        // Taking it down changes the task's id, which brings us back to put the next one up.
        guard alert == nil else { return takeAlertDown() }
        if let alertCameDown {
            try? await Task.sleep(until: alertCameDown + alertGap, clock: .continuous)
        }
        if !Task.isCancelled { alert = wantedAlert }
    }

    private var phaseScreen: some View {
        Group {
            switch app.phase {
            case .loading:
                LoadingView(app: app)
            case .signedOut:
                SignInView(auth: app.auth)
            case .needsHousehold:
                CreateOrJoinView(app: app, leaving: leaving)
            case .setup:
                SetupFlowView(app: app, leaving: leaving)
                    // A new model for each household. If a draft was kept, it is loaded into it.
                    .id(app.householdID)
            case .pickMe:
                WhichIsYouView(app: app)
            case .ready:
                MainTabView(app: app, leaving: leaving)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
