import SwiftUI

/// Where an invite code is typed, or arrives from a link. Shown in place of the two choices.
struct JoinCodeView: View {
    @Bindable var model: CreateOrJoinModel
    @FocusState private var isTypingCode: Bool

    var body: some View {
        ScreenTitle("Join with a code")

        FieldCard("Invite code", text: $model.code, label: "Invite code", isFocused: $isTypingCode)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .submitLabel(.join)
            .onSubmit(join)
            .disabled(model.isBusy)

        PrimaryButton(
            "Join",
            isEnabled: !model.isBusy,
            progressLabel: model.progress?.rawValue,
            action: join
        )

        ErrorNote(model.error)

        TextLink("Back", isEnabled: !model.isBusy) {
            model.showChoices()
        }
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
