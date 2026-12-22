import SwiftUI

/// Shows the screen for the app's phase.
struct RootView: View {
    @Bindable var app: AppModel
    @State private var table = Table()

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
        .alert("You're already in a household.", isPresented: $app.showsAlreadyInHousehold) {
            Button("OK", role: .cancel) {}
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
