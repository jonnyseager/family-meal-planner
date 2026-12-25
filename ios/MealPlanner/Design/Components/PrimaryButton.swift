import SwiftUI

/// The one main action on a screen. Outlined, the other choice beside it.
struct PrimaryButton: View {
    private let title: String
    private let systemImage: String?
    private let isOutlined: Bool
    private let isEnabled: Bool
    private let progressLabel: String?
    private let action: () -> Void

    /// `progressLabel` is set while the action is being waited for, and is what VoiceOver then says.
    init(
        _ title: String,
        systemImage: String? = nil,
        isOutlined: Bool = false,
        isEnabled: Bool = true,
        progressLabel: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isOutlined = isOutlined
        self.isEnabled = isEnabled
        self.progressLabel = progressLabel
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            PrimaryButtonLabel(
                title: title, systemImage: systemImage, isOutlined: isOutlined, isEnabled: isEnabled,
                isBusy: progressLabel != nil
            )
        }
        .buttonStyle(PressStyle())
        .disabled(!isEnabled)
        .accessibilityLabel(progressLabel ?? title)
    }
}

/// How the main action looks, for a control that is not a `Button`.
struct PrimaryButtonLabel: View {
    let title: String
    var systemImage: String?
    var isOutlined = false
    var isEnabled = true
    var isBusy = false

    var body: some View {
        HStack(spacing: Space.s) {
            if let systemImage { Image(systemName: systemImage) }
            Text(title)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.bodyText.weight(.semibold))
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: 50)
        .showingProgress(isBusy)
        .foregroundStyle(isEnabled ? (isOutlined ? Palette.brand : Palette.onBrand) : Palette.mute)
        .background(fill, in: .rect(cornerRadius: Radius.card))
        .overlay {
            if isOutlined {
                RoundedRectangle(cornerRadius: Radius.card)
                    .strokeBorder(isEnabled ? Palette.brand : Palette.track, lineWidth: 1.5)
            }
        }
        .contentShape(.rect(cornerRadius: Radius.card))
    }

    private var fill: Color {
        if isOutlined { return .clear }
        return isEnabled ? Palette.brand : Palette.soft
    }
}

extension View {
    /// A spinner in place of the words. They keep their room, so nothing moves.
    func showingProgress(_ isShown: Bool) -> some View {
        opacity(isShown ? 0 : 1)
            .overlay {
                if isShown {
                    ProgressView()
                        .tint(Palette.mute)
                }
            }
    }
}

/// Dims while pressed only. The plain style also fades a disabled label until it is hard to read.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PrimaryButton("Plan my week") {}
        PrimaryButton("Plan my week", isEnabled: false) {}
        PrimaryButton("Join with a code", isOutlined: true) {}
        PrimaryButton("Join with a code", isOutlined: true, isEnabled: false) {}
        PrimaryButton("Invite another adult", systemImage: "person.badge.plus", isOutlined: true) {}
    }
}
#endif
