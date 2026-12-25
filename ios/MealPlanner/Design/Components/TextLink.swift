import SwiftUI

/// A lesser action, under the main one.
struct TextLink: View {
    private let title: String
    /// Said before it, on the same line if there is room. It can be tapped too.
    private let lead: String?
    private let isEnabled: Bool
    private let isDestructive: Bool
    private let progressLabel: String?
    private let minHeight: CGFloat
    private let action: () -> Void

    init(
        _ title: String, after lead: String? = nil, isEnabled: Bool = true, isDestructive: Bool = false,
        progressLabel: String? = nil, minHeight: CGFloat = 44, action: @escaping () -> Void
    ) {
        self.title = title
        self.lead = lead
        self.isEnabled = isEnabled
        self.isDestructive = isDestructive
        self.progressLabel = progressLabel
        self.minHeight = minHeight
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            words
                .font(.bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .contentShape(.rect)
                .showingProgress(progressLabel != nil)
        }
        .buttonStyle(.plain)
        .foregroundStyle(!isEnabled ? Palette.mute : isDestructive ? Palette.danger : Palette.brand)
        .disabled(!isEnabled)
        .accessibilityLabel(progressLabel ?? [lead, title].compactMap(\.self).joined(separator: " "))
        // What someone using Voice Control would say.
        .accessibilityInputLabels([title])
    }

    private var words: Text {
        let link = Text(title).underline()
        guard let lead else { return link }
        return Text("\(Text(lead).foregroundStyle(Palette.mute)) \(link)")
    }
}
