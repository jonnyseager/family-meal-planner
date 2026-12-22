import SwiftUI

/// Waiting to hear which household this adult is in, or saying why that can't be heard.
struct LoadingView: View {
    let app: AppModel

    var body: some View {
        Group {
            if let error = app.loadError {
                TableScreen(error: error) {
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
                }
                .tableScene(.signIn)
            } else {
                // Bare cloth, so that no dish flashes past on a quick start.
                ProgressView()
                    .tint(Palette.ink)
                    .accessibilityLabel("Loading")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .tableScene(.loading)
            }
        }
        // The first time it fails. Each "Try again" reads out its own answer.
        .onChange(of: app.loadError, initial: true) { announce(app.loadError) }
    }
}
