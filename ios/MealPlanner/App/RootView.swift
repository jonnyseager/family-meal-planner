import SwiftUI

/// Shows the screen for the app's phase.
struct RootView: View {
    let app: AppModel
    @State private var table = Table()
    /// The alert that is up. It follows `wantedAlert`, a moment behind.
    @State private var alert: AppAlert?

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
            if [.loading, .signedOut, .needsHousehold, .pickMe].contains(app.phase) {
                TableBackdrop(table: table)
            }
            phaseScreen
        }
        .background(Palette.background)
        .environment(table)
        .alert("You're already in a household.", isPresented: Binding(
            get: { alert == .alreadyInHousehold },
            set: { if !$0, alert == .alreadyInHousehold { app.showsAlreadyInHousehold = false } }
        )) {
            Button("OK", role: .cancel) {}
        }
        // Only OK settles a notice. SwiftUI also closes an alert for reasons of its own.
        .alert(
            shownNotice?.title ?? "",
            isPresented: Binding(get: { shownNotice != nil }, set: { _ in }),
            presenting: shownNotice
        ) { notice in
            Button("OK", role: .cancel) {
                alert = nil
                // Not if it has changed under the alert: the new one has not been read.
                if app.visibleSetupNotice == notice { app.dismissSetupNotice() }
            }
        } message: { notice in
            Text(notice.message)
        }
        // SwiftUI loses an alert that is put up while another is still going, and then shows
        // neither. So the old one comes down first, and the next waits until it has gone.
        .task(id: wantedAlert) {
            alert = nil
            guard wantedAlert != nil else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { alert = wantedAlert }
        }
        .task { await app.start() }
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
                placeholder("Setup")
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
