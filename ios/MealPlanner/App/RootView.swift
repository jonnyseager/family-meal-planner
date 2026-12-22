import SwiftUI

/// Shows the screen for the app's phase.
struct RootView: View {
    @Bindable var app: AppModel

    var body: some View {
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
        .background(Palette.background)
        .alert("You're already in a household.", isPresented: $app.showsAlreadyInHousehold) {
            Button("OK", role: .cancel) {}
        }
        .task { await app.start() }
    }

    /// Stands in until the screen is built.
    private func placeholder(_ title: String) -> some View {
        Text(title)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
    }
}
