import SwiftUI

/// A lesser action, under the main one.
struct TextLink: View {
    private let title: String
    private let isEnabled: Bool
    private let isDestructive: Bool
    private let progressLabel: String?
    private let minHeight: CGFloat
    private let action: () -> Void

    init(
        _ title: String, isEnabled: Bool = true, isDestructive: Bool = false, progressLabel: String? = nil,
        minHeight: CGFloat = 44, action: @escaping () -> Void
    ) {
        self.title = title
        self.isEnabled = isEnabled
        self.isDestructive = isDestructive
        self.progressLabel = progressLabel
        self.minHeight = minHeight
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bodyText)
                .underline()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .contentShape(.rect)
                .showingProgress(progressLabel != nil)
        }
        .buttonStyle(.plain)
        .foregroundStyle(!isEnabled ? Palette.mute : isDestructive ? Palette.danger : Palette.brand)
        .disabled(!isEnabled)
        .accessibilityLabel(progressLabel ?? title)
    }
}
