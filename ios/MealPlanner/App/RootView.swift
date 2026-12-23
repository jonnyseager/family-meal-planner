import SwiftUI

/// Shows the screen for the app's phase.
struct RootView: View {
    let app: AppModel
    /// Between one alert coming down and the next going up. Tests make it long, to see who waits.
    var alertGap = Duration.milliseconds(600)
    @State private var table = Table()
    /// The alert that is up. It follows `wantedAlert`.
    @State private var alert: AppAlert?
    /// When the last one was taken down.
    @State private var alertCameDown: ContinuousClock.Instant?

    private enum AppAlert: Equatable {
        case alreadyInHousehold
        case setup(SetupNotice)
    }

    private var wantedAlert: AppAlert? {
        app.showsAlreadyInHousehold ? .alreadyInHousehold : app.visibleSetupNotice.map(AppAlert.setup)
    }

    private var shownNotice: SetupNotice? {
        if case .setup(let notice) = alert { notice } else { nil }
    }

    var body: some View {
        ZStack {
            // One table behind all of these, so that its dishes can move from screen to screen.
            if [.loading, .signedOut, .needsHousehold, .setup, .pickMe].contains(app.phase) {
                TableBackdrop(table: table)
            }
            phaseScreen
        }
        .background(Palette.background)
        .environment(table)
        .alert("You're already in a household.", isPresented: Binding(
            get: { alert == .alreadyInHousehold },
            set: {
                guard !$0, alert == .alreadyInHousehold else { return }
                takeAlertDown()
                app.showsAlreadyInHousehold = false
            }
        )) {
            Button("OK", role: .cancel) {}
        }
        // Only OK settles a notice. SwiftUI also closes an alert for reasons of its own.
        .alert(
            shownNotice?.title ?? "",
            isPresented: Binding(
                get: { shownNotice != nil },
                // Closed, by OK or not. If the notice is still owed it goes up again.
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
                CreateOrJoinView(app: app)
            case .setup:
                SetupFlowView(app: app)
            case .pickMe:
                WhichIsYouView(app: app)
            case .ready:
                placeholder("Ready")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Stands in until the screen is built.
    private func placeholder(_ title: String) -> some View {
        Text(title)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
    }
}
