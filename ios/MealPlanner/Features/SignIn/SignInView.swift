import AuthenticationServices
import SwiftUI

/// Sign in with Apple, or with a code sent by email.
struct SignInView: View {
    @State private var model: SignInModel
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric private var appleButtonHeight: CGFloat = 50
    @FocusState private var isTypingEmail: Bool
    /// The room there is with no keyboard up.
    @State private var screenHeight: CGFloat = 0

    init(auth: AuthServicing) {
        _model = State(initialValue: SignInModel(auth: auth))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                header
                if model.stage == .start {
                    start
                } else {
                    EmailCodeView(model: model)
                }
                Text("We only use your email to sign you in.")
                    .font(.captionText)
                    .foregroundStyle(Palette.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("smallPrint")
            }
            // No wider than the Apple button can be.
            .frame(maxWidth: 375)
            .padding(Space.xl)
            // Centred when it fits, from the top when it has to scroll. Centred on the whole
            // screen: centred on what a keyboard leaves, a button would move as it came and went.
            .frame(maxWidth: .infinity, minHeight: screenHeight)
        }
        .background {
            Color.clear
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { screenHeight = $0 }
                .ignoresSafeArea(.keyboard)
        }
        .scrollDismissesKeyboard(.interactively)
        // Keeps scrolled content from running under the status bar.
        .clipped()
        .background(Palette.background)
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

        SignInField("Email", text: $model.email, label: "Email", isFocused: $isTypingEmail)
            .keyboardType(.emailAddress)
            .textContentType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.send)
            .onSubmit(sendCode)
            .disabled(model.isBusy)

        PrimaryButton(
            "Email me a code",
            isEnabled: !model.isBusy,
            progressLabel: model.progress?.rawValue,
            action: sendCode
        )

        SignInError(model.error)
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
            .fill(Palette.line)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func sendCode() {
        // Puts the keyboard away, so that it does not hide an error.
        isTypingEmail = false
        Task {
            await model.sendCode()
            announce(model.error ?? (model.stage == .codeSent ? model.codeSentSentence : nil))
        }
    }
}

/// A one-line field on a card.
struct SignInField: View {
    private let prompt: String
    @Binding private var text: String
    private let label: String
    private let isFocused: FocusState<Bool>.Binding

    init(_ prompt: String, text: Binding<String>, label: String, isFocused: FocusState<Bool>.Binding) {
        self.prompt = prompt
        _text = text
        self.label = label
        self.isFocused = isFocused
    }

    var body: some View {
        TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Palette.mute))
            .focused(isFocused)
            // Otherwise VoiceOver reads the shorter prompt.
            .accessibilityLabel(label)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .frame(minHeight: 50)
            .background(Palette.card, in: .rect(cornerRadius: Radius.chip))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.chip)
                    .strokeBorder(Palette.line)
            }
            // The field itself is one line high. A tap anywhere on the card reaches it.
            .contentShape(.rect(cornerRadius: Radius.chip))
            .onTapGesture { isFocused.wrappedValue = true }
    }
}

/// What went wrong, under the button that was pressed. Nothing when all is well.
struct SignInError: View {
    private let message: String?

    init(_ message: String?) {
        self.message = message
    }

    var body: some View {
        if let message {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Image(systemName: "exclamationmark.circle")
                    .accessibilityHidden(true)
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.calloutText)
            .foregroundStyle(Palette.danger)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Reads a message out to VoiceOver. Called after each action, so a repeat is heard again.
@MainActor
func announce(_ message: String?) {
    guard let message else { return }
    AccessibilityNotification.Announcement(message).post()
}
