import SwiftUI

/// Waiting to hear which household this adult is in, or saying why that can't be heard.
struct LoadingView: View {
    let app: AppModel

    var body: some View {
        CentredScreen {
            if let error = app.loadError {
                ScreenTitle("Meal Planner")
                ErrorNote(error)
                PrimaryButton(
                    "Try again",
                    isEnabled: !app.isRefreshing,
                    progressLabel: app.isRefreshing ? "Loading" : nil
                ) {
                    Task {
                        await app.refresh()
                        announce(app.loadError)
                    }
                }
            } else {
                ProgressView()
                    .tint(Palette.mute)
                    .accessibilityLabel("Loading")
                    .frame(maxWidth: .infinity)
            }
        }
        // The first time it fails. Each "Try again" reads out its own answer.
        .onChange(of: app.loadError, initial: true) { announce(app.loadError) }
    }
}
