import SwiftUI

/// Where the emailed code is typed. Shown in place of the sign-in choices.
struct EmailCodeView: View {
    @Bindable var model: SignInModel
    @FocusState private var isTypingCode: Bool

    var body: some View {
        sentTo

        SignInField("Code", text: $model.code, label: "6-digit code", isFocused: $isTypingCode)
            .textContentType(.oneTimeCode)
            .keyboardType(.numberPad)

        PrimaryButton(
            "Sign in",
            isEnabled: !model.isBusy,
            progressLabel: model.progress == .checkingCode ? model.progress?.rawValue : nil
        ) {
            // The number pad has no key to close it, and would hide an error.
            isTypingCode = false
            Task {
                await model.verify()
                announce(model.error)
            }
        }

        SignInError(model.error)

        if let notice = model.notice {
            SoftNote(notice, systemImage: "envelope")
        }

        VStack(spacing: 0) {
            link(
                "Send a new code",
                progressLabel: model.progress == .sendingNewCode ? model.progress?.rawValue : nil
            ) {
                Task {
                    await model.sendCode()
                    announce(model.error ?? model.notice)
                }
            }
            link("Use a different email") {
                model.useDifferentEmail()
            }
        }
    }

    /// The address has its own line, and stays whole on it whenever it fits. A wider one breaks
    /// between any two characters: left to wrap, it is hyphenated at large text sizes, and the
    /// hyphen reads as part of the address.
    private var sentTo: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SignInModel.codeSentLead)
            ViewThatFits(in: .horizontal) {
                Text("\(model.sentEmail).")
                    .lineLimit(1)
                Text(model.sentEmail.map(String.init).joined(separator: "\u{200B}") + ".")
            }
        }
        .font(.bodyText)
        .foregroundStyle(Palette.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.codeSentSentence)
        .accessibilityAddTraits(.isStaticText)
    }

    private func link(_ title: String, progressLabel: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.bodyText)
                .underline()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
                .showingProgress(progressLabel != nil)
        }
        .buttonStyle(.plain)
        .foregroundStyle(model.isBusy ? Palette.mute : Palette.brand)
        .disabled(model.isBusy)
        .accessibilityLabel(progressLabel ?? title)
    }
}
