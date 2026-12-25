import SwiftUI

/// For an adult who is not in a household: start one, or join one.
struct CreateOrJoinView: View {
    private let app: AppModel
    @State private var model: CreateOrJoinModel

    init(app: AppModel, leaving: LeavingModel) {
        self.app = app
        _model = State(initialValue: CreateOrJoinModel(app: app, leaving: leaving))
    }

    var body: some View {
        // One container for all three screens, so that a link is watched for whichever is showing.
        ZStack {
            // Only once a read has failed: a read that worked leaves `isIn` set too, as the
            // screen goes.
            if model.isNotRead {
                notLoaded
            } else if model.isJoining {
                JoinCodeView(model: model)
            } else {
                choices
            }
        }
        // On an iPhone "Sign out" comes up where "Back" was, and asks nothing.
        .modifier(DoubleTapGuard { [model] in [model.isNotRead, model.isJoining] })
        // A link may have opened the app, arrive while this is showing, or have had to wait.
        .onChange(of: app.pendingInviteCode, initial: true) { model.takePendingCode() }
        .onChange(of: model.isBusy) { model.takePendingCode() }
    }

    private var choices: some View {
        TableScreen(error: model.error) {
            ScreenTitle("Set up your household")
                .padding(.bottom, Space.s)

            PrimaryButton(
                "Start a new household",
                isEnabled: !model.isBusy,
                progressLabel: model.progress?.rawValue
            ) {
                Task {
                    await model.create()
                    announce(model.announcement)
                }
            }

            ErrorNote(model.error)

            PrimaryButton("Join with a code", isOutlined: true, isEnabled: !model.isBusy) {
                model.showJoin()
            }

            Text("Joining someone? Ask them for the 6-character code from their Family tab.")
                .font(.calloutText)
                .foregroundStyle(Palette.mute)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)

            TextLink(
                "Sign out", after: "Wrong account?", isEnabled: !model.isBusy,
                progressLabel: model.isSigningOut ? LeavingModel.Step.signingOut.label : nil
            ) {
                Task { await model.signOut() }
            }
        }
        .tableScene(.start)
    }

    /// The household was made or joined, but could not be read.
    private var notLoaded: some View {
        TableScreen(error: app.loadError) {
            ScreenTitle(app.joinedThisSession ? "You've joined" : "Your household is ready")

            ErrorNote(app.loadError)

            PrimaryButton(
                "Try again",
                isEnabled: !model.isBusy,
                progressLabel: model.progress?.rawValue
            ) {
                Task {
                    await model.retry()
                    announce(model.announcement)
                }
            }
        }
        .tableScene(.signIn)
    }
}
