import SwiftUI

/// What went wrong, placed by each screen near what was being done. Nothing when all is well.
struct ErrorNote: View {
    /// What `tableScrolling(to:)` scrolls to.
    static let scrollID = "errorNote"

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
            .id(Self.scrollID)
        }
    }
}

/// Reads a message out to VoiceOver. Called after each action, so a repeat is heard again.
@MainActor
func announce(_ message: String?) {
    guard let message else { return }
    AccessibilityNotification.Announcement(message).post()
}
