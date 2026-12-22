import SwiftUI

/// The one main action on a screen.
struct PrimaryButton: View {
    private let title: String
    private let isEnabled: Bool
    private let action: () -> Void

    init(_ title: String, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bodyText.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(isEnabled ? Palette.onBrand : Palette.mute)
                .background(isEnabled ? Palette.brand : Palette.soft, in: .rect(cornerRadius: Radius.card))
                .contentShape(.rect(cornerRadius: Radius.card))
        }
        .buttonStyle(PressStyle())
        .disabled(!isEnabled)
    }
}

/// Dims while pressed only. The plain style also fades a disabled label until it is hard to read.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PrimaryButton("Plan my week") {}
        PrimaryButton("Plan my week", isEnabled: false) {}
    }
}
#endif
