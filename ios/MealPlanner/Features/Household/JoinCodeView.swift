import SwiftUI

/// Where an invite code is typed, or arrives from a link. Shown in place of the two choices.
struct JoinCodeView: View {
    @Bindable var model: CreateOrJoinModel
    @FocusState private var isTypingCode: Bool

    var body: some View {
        TableScreen(error: model.error) {
            VStack(alignment: .leading, spacing: Space.s) {
                ScreenTitle("Join with a code")
                Text("Ask them for the 6-character code from their Family tab.")
                    .font(.bodyText)
                    .foregroundStyle(Palette.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, Space.s)

            CodeField(
                .invite, text: $model.code, label: "Invite code",
                isWrong: model.isCodeWrong, isFocused: $isTypingCode, onSubmit: join
            )
            .disabled(model.isBusy)

            ErrorNote(model.error)

            PrimaryButton(
                "Join",
                isEnabled: !model.isBusy,
                progressLabel: model.progress?.rawValue,
                action: join
            )

            TextLink("Back", isEnabled: !model.isBusy) {
                model.showChoices()
            }
        }
        .tableScene(isTypingCode ? .join : .codeResting)
    }

    private func join() {
        Task {
            // Puts the keyboard away, so that it does not hide an error. In a task of its own: done
            // while the keyboard's Join is still being handled, it can leave the keyboard up.
            isTypingCode = false
            await model.join()
            announce(model.announcement)
        }
    }
}
