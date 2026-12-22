import AuthenticationServices
import SwiftUI

/// Sign in with Apple, or with a code sent by email.
struct SignInView: View {
    @State private var model: SignInModel
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric private var appleButtonHeight: CGFloat = 50
    @FocusState private var isTypingEmail: Bool

    init(auth: AuthServicing) {
        _model = State(initialValue: SignInModel(auth: auth))
    }

    var body: some View {
        if model.stage == .start {
            TableScreen(error: model.error) {
                header
                start
                Text("We only use your email to sign you in.")
                    .font(.captionText)
                    .foregroundStyle(Palette.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("smallPrint")
            }
            .tableScene(.signIn)
        } else {
            EmailCodeView(model: model)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Meal Planner")
                .font(.largeTitleRubik)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Plan the week's meals for everyone at home.")
                .font(.bodyText)
                .foregroundStyle(Palette.mute)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, Space.s)
    }

    @ViewBuilder
    private var start: some View {
        appleButton

        HStack(spacing: Space.m) {
            rule
            Text("or")
                .font(.calloutText)
                .foregroundStyle(Palette.mute)
            rule
        }

        FieldCard("Email", text: $model.email, label: "Email", isFocused: $isTypingEmail)
            .keyboardType(.emailAddress)
            .textContentType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.send)
            .onSubmit(sendCode)
            .disabled(model.isBusy)

        // Above the button, so that a keyboard does not hide it.
        ErrorNote(model.error)

        PrimaryButton(
            "Email me a code",
            isEnabled: !model.isBusy,
            progressLabel: model.progress?.rawValue,
            action: {
                // Puts the keyboard away, so that it does not hide an error. Only here: the
                // keyboard's Send is left to put itself away.
                isTypingEmail = false
                sendCode()
            }
        )
    }

    private var appleButton: some View {
        let scheme = model.appleButtonScheme(for: colorScheme)
        return SignInWithAppleButton(.signIn) { request in
            model.prepareApple(request, buttonScheme: scheme)
        } onCompletion: { result in
            Task {
                await model.finishApple(result)
                announce(model.error)
            }
        }
        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
        // The button does not restyle itself when the appearance changes.
        .id(scheme)
        // Its words grow with its height.
        .frame(height: min(appleButtonHeight, 64))
        .clipShape(.rect(cornerRadius: Radius.card))
        .disabled(model.isBusy)
    }

    private var rule: some View {
        Rectangle()
            .fill(Palette.track)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func sendCode() {
        Task {
            await model.sendCode()
            announce(model.error ?? (model.stage == .codeSent ? model.codeSentSentence : nil))
        }
    }
}
