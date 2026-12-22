import SwiftUI

/// A lesser action, under the main one.
struct TextLink: View {
    private let title: String
    private let isEnabled: Bool
    private let progressLabel: String?
    private let action: () -> Void

    init(_ title: String, isEnabled: Bool = true, progressLabel: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.progressLabel = progressLabel
        self.action = action
    }

    var body: some View {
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
        .foregroundStyle(isEnabled ? Palette.brand : Palette.mute)
        .disabled(!isEnabled)
        .accessibilityLabel(progressLabel ?? title)
    }
}
