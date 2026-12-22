import SwiftUI

/// For an adult who is not in a household: start one, or join one.
struct CreateOrJoinView: View {
    private let app: AppModel
    @State private var model: CreateOrJoinModel

    init(app: AppModel) {
        self.app = app
        _model = State(initialValue: CreateOrJoinModel(app: app))
    }

    var body: some View {
        CentredScreen {
            // Not while the first read is still out: the form stays, with its button waiting.
            if model.isIn && model.progress != .creating && model.progress != .joining {
                notLoaded
            } else if model.isJoining {
                JoinCodeView(model: model)
            } else {
                choices
            }
        }
        // A link may have opened the app, arrive while this is showing, or have had to wait.
        .onChange(of: app.pendingInviteCode, initial: true) { model.takePendingCode() }
        .onChange(of: model.isBusy) { model.takePendingCode() }
    }

    @ViewBuilder
    private var choices: some View {
        ScreenTitle("Set up your household")

        PrimaryButton(
            "Start a new household",
            isEnabled: !model.isBusy,
            progressLabel: model.progress?.rawValue
        ) {
            Task {
                await model.create()
                announce(model.error ?? app.loadError)
            }
        }

        ErrorNote(model.error)

        TextLink("Join with a code", isEnabled: !model.isBusy) {
            model.showJoin()
        }

        Text("Joining someone? Ask them for the 6-character code from their Family tab.")
            .font(.calloutText)
            .foregroundStyle(Palette.mute)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    /// The household was made or joined, but could not be read.
    @ViewBuilder
    private var notLoaded: some View {
        ScreenTitle(app.joinedThisSession ? "You've joined" : "Your household is ready")

        ErrorNote(app.loadError)

        PrimaryButton(
            "Try again",
            isEnabled: !model.isBusy,
            progressLabel: model.progress?.rawValue
        ) {
            Task {
                await model.retry()
                announce(app.loadError)
            }
        }
    }
}
