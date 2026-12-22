import SwiftUI

/// Where the emailed code is typed. Shown in place of the sign-in choices.
struct EmailCodeView: View {
    @Bindable var model: SignInModel
    @FocusState private var isTypingCode: Bool

    var body: some View {
        TableScreen(error: model.error) {
            VStack(alignment: .leading, spacing: Space.s) {
                ScreenTitle("Check your email")
                sentTo
            }
            .padding(.bottom, Space.s)

            CodeField(
                .email, text: $model.code, label: "6-digit code",
                isWrong: model.isCodeWrong, isFocused: $isTypingCode
            )
            .onChange(of: model.code) {
                Task {
                    if await model.codeChanged(whenStarted: checkStarted) {
                        announce(model.error)
                    }
                }
            }

            ErrorNote(model.error)

            PrimaryButton(
                "Sign in",
                isEnabled: !model.isBusy,
                progressLabel: model.progress == .checkingCode ? model.progress?.rawValue : nil
            ) {
                // The number pad has no key to close it, and would hide an error.
                isTypingCode = false
                Task {
                    await model.verify(whenStarted: checkStarted)
                    announce(model.error)
                }
            }

            if let notice = model.notice {
                SoftNote(notice, systemImage: "envelope")
            }

            // Side by side, or one above the other when they don't fit.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.l) {
                    newCodeLink.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    differentEmailLink.fixedSize(horizontal: true, vertical: false)
                }
                VStack(spacing: 0) {
                    newCodeLink
                    differentEmailLink
                }
            }
        }
        .tableScene(isTypingCode ? .emailCode : .codeResting)
    }

    private var newCodeLink: some View {
        TextLink(
            "Send a new code",
            isEnabled: !model.isBusy,
            progressLabel: model.progress == .sendingNewCode ? model.progress?.rawValue : nil
        ) {
            Task {
                await model.sendCode()
                announce(model.error ?? model.notice)
            }
        }
    }

    private var differentEmailLink: some View {
        TextLink("Use a different email", isEnabled: !model.isBusy) {
            model.useDifferentEmail()
        }
    }

    /// The same for the button and for a code that is checked as soon as it is complete.
    private func checkStarted() {
        isTypingCode = false
        announce(SignInModel.Progress.checkingCode.rawValue)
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
        .foregroundStyle(Palette.mute)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.codeSentSentence)
        .accessibilityAddTraits(.isStaticText)
    }
}
