import SwiftUI

/// Lets another adult in: the code that works now, to send or copy, or a way to make one.
struct InviteSheet: View {
    let model: InviteModel
    /// The code that has just been copied, for as long as the button says so.
    @State private var copied: String?
    @State private var timesCopied = 0
    @AccessibilityFocusState private var isOnCode: Bool
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        FittedSheet(error: error) {
            ScreenTitle("Invite another adult", font: .questionRubik)
            Text(words)
                .font(.bodyText)
                .foregroundStyle(Palette.mute)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.s)
            switch model.state {
            case .reading:
                reading
            case .unreadable(let why):
                ErrorNote(why)
                    .padding(.top, Space.l)
                PrimaryButton(
                    "Try again", isEnabled: !model.isReading, progressLabel: model.isReading ? "Loading" : nil
                ) {
                    Task {
                        await model.read()
                        announce(error)
                    }
                }
                .padding(.top, Space.xxl)
            case .noCode:
                note
                // It is read again when the app comes back, and by then there may be one.
                PrimaryButton(
                    model.isReading ? checking : "Make a code", isEnabled: !model.isMaking && !model.isReading,
                    progressLabel: model.isMaking ? "Making a code" : nil, action: make
                )
                .padding(.top, Space.xxl)
            case .code(let invite):
                works(invite)
            }
        }
        .task {
            await model.open()
            announce(error)
        }
        // It may have been used, or another adult have made a new one, while the app was away.
        .onChange(of: scenePhase) {
            if $1 == .active { Task { await model.read() } }
        }
    }

    private var words: String {
        let always = "They'll get the same plan and list, and can change things too."
        return model.state == .noCode ? "\(always) We'll make a code for you to send them." : always
    }

    /// Whatever went wrong, in any state.
    private var error: String? {
        if case .unreadable(let why) = model.state { why } else { model.error }
    }

    /// Why there is no new code.
    @ViewBuilder
    private var note: some View {
        if let error = model.error {
            ErrorNote(error)
                .padding(.top, Space.l)
        }
    }

    private let checking = "Checking for a code"

    private var reading: some View {
        HStack(spacing: Space.m) {
            ProgressView()
                .tint(Palette.mute)
                .accessibilityHidden(true)
            Text(checking)
                .font(.noteText)
                .foregroundStyle(Palette.mute)
                .fixedSize(horizontal: false, vertical: true)
        }
        // About as tall as the button that may take its place.
        .frame(maxWidth: .infinity, minHeight: 50)
        .padding(.top, Space.xxl)
    }

    // MARK: With a code

    @ViewBuilder
    private func works(_ invite: Invite) -> some View {
        card(invite)
            .padding(.top, Space.l)
        Text("This code works until \(lastDay(of: invite)), for one person.")
            .font(.noteText)
            .foregroundStyle(Palette.mute)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.xs)
            .padding(.top, Space.m)
        note
        // Nothing to send while it is being replaced.
        ShareLink(item: inviteMessage(invite)) {
            PrimaryButtonLabel(
                title: "Send invite", systemImage: "square.and.arrow.up", isEnabled: !model.isMaking
            )
        }
        .buttonStyle(PressStyle())
        .disabled(model.isMaking)
        .accessibilityLabel("Send invite")
        .padding(.top, Space.xxl)
        TextLink(
            "Make a new code", isEnabled: !model.isMaking, progressLabel: model.isMaking ? "Making a code" : nil,
            minHeight: smallestSheetTarget, action: make
        )
        .padding(.top, Space.s)
        Text("That stops the old one working.")
            .font(.noteText)
            .foregroundStyle(Palette.mute)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    /// The code beside its button on one line. Where that does not fit, as in large text, the button goes
    /// under it, and the code may take two lines.
    private func card(_ invite: Invite) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.m) {
                figure(invite.code)
                    .fixedSize()
                Spacer(minLength: 0)
                copyButton(invite.code, at: .trailing)
            }
            VStack(alignment: .leading, spacing: Space.m) {
                figure(invite.code)
                    .fixedSize(horizontal: false, vertical: true)
                copyButton(invite.code, at: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, Space.xl)
        .padding(.trailing, Space.m)
        .padding(.vertical, Space.l)
        .background(Palette.card, in: .rect(cornerRadius: Radius.card))
    }

    /// In two halves, which are easier to read out. VoiceOver reads it letter by letter.
    private func figure(_ code: String) -> some View {
        Text("\(code.prefix(3)) \(code.dropFirst(3))")
            .font(.inviteFigure)
            .tracking(2)
            .foregroundStyle(model.isMaking ? Palette.mute : Palette.ink)
            .accessibilityLabel(Text(code).speechSpellsOutCharacters())
            .accessibilityFocused($isOnCode)
    }

    private func copyButton(_ code: String, at edge: Alignment) -> some View {
        let hasCopied = copied == code
        return ZStack(alignment: edge) {
            // The room for the word is kept, so that nothing moves.
            copiedLabel.hidden()
            Button {
                UIPasteboard.general.string = code
                copied = code
                timesCopied += 1
                announce("Copied")
            } label: {
                Group {
                    if hasCopied {
                        copiedLabel
                    } else {
                        Image(systemName: "square.on.square")
                            .font(.bodyText)
                            // In large text it is wider than the least there is.
                            .padding(Space.m)
                            .frame(minWidth: smallestSheetTarget, minHeight: smallestSheetTarget)
                    }
                }
                .foregroundStyle(model.isMaking ? Palette.mute : Palette.ink)
                .background(Palette.soft, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(PressStyle())
            .disabled(model.isMaking)
            .accessibilityLabel(hasCopied ? "Copied" : "Copy code")
        }
        .task(id: timesCopied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = nil }
        }
    }

    private var copiedLabel: some View {
        Text("Copied")
            .font(.noteText.weight(.semibold))
            .fixedSize()
            .padding(Space.m)
            .frame(minHeight: smallestSheetTarget)
    }

    private func make() {
        Task {
            await model.make()
            announce(error)
            // The button that was tapped has gone, or a different code is there.
            if error == nil { isOnCode = true }
        }
    }
}

#if DEBUG
#Preview {
    if let app = offlineModel(arguments: ["-signedIn", "familytwo"]) {
        Color.clear.sheet(isPresented: .constant(true)) { InviteSheet(model: InviteModel(app: app)) }
    }
}
#endif
