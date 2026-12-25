import SwiftUI

extension FamilyModel.Note {
    var text: String {
        switch self {
        case .allergiesNotRead: "We couldn't read everyone's allergies."
        case .notChecked: "We couldn't check for changes."
        case .whichIsYou: "Which of these is you?"
        }
    }

    var button: String {
        switch self {
        case .allergiesNotRead, .notChecked: "Try again"
        case .whichIsYou: "Choose"
        }
    }
}

/// The one thing there is to say about the people on the Family tab, and what to do about it.
struct FamilyNote: View {
    let note: FamilyModel.Note
    /// They are being read again.
    let isReading: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m))
            : AnyLayout(HStackLayout(spacing: Space.m))
        layout {
            Text(note.text)
                .font(.noteText)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilitySortPriority(ReadingOrder.note)
            button
                .accessibilitySortPriority(ReadingOrder.note)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .background(Palette.soft, in: .rect(cornerRadius: Radius.card))
    }

    private var button: some View {
        // Choosing does not wait for them.
        let isBusy = isReading && note != .whichIsYou
        return Button(action: action) {
            Text(note.button)
                .font(.noteText.weight(.semibold))
                .fixedSize()
                .opacity(isBusy ? 0 : 1)
                .overlay {
                    if isBusy {
                        ProgressView()
                            .tint(Palette.onBrand)
                    }
                }
                .foregroundStyle(Palette.onBrand)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
                .frame(minHeight: 40)
                .background(Palette.brand, in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .disabled(isBusy)
        .accessibilityLabel(isBusy ? "Loading" : note.button)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        FamilyNote(note: .whichIsYou, isReading: false) {}
        FamilyNote(note: .allergiesNotRead, isReading: false) {}
        FamilyNote(note: .notChecked, isReading: true) {}
    }
}
#endif
