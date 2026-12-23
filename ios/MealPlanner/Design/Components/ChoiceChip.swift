import SwiftUI

/// A chip that switches a choice on and off, such as a diet or an allergy.
struct ChoiceChip: View {
    enum Tone {
        case plain, allergy
    }

    private let title: String
    @Binding private var isOn: Bool
    private let tone: Tone
    private let isBesideField: Bool

    /// `isBesideField` is as tall as a `FieldCard`, with its corners.
    init(_ title: String, isOn: Binding<Bool>, tone: Tone, isBesideField: Bool = false) {
        self.title = title
        _isOn = isOn
        self.tone = tone
        self.isBesideField = isBesideField
    }

    var body: some View {
        Button {
            isOn.toggle()
            Haptics.tap()
        } label: {
            HStack(spacing: Space.xs) {
                // A symbol as well as colour, so "on" never rests on colour alone.
                if isOn {
                    Image(systemName: tone == .allergy ? "exclamationmark.triangle.fill" : "checkmark")
                        .accessibilityHidden(true)
                }
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.calloutText)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s)
            .frame(minWidth: 44, minHeight: isBesideField ? FieldCard.height : 44)
            .foregroundStyle(foreground)
            .background(fill, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(border, lineWidth: isOn ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: radius))
        }
        .buttonStyle(.plain)
        // "Nuts" on its own could be something they like.
        .accessibilityLabel(tone == .allergy ? "\(title) allergy" : title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var radius: CGFloat { isBesideField ? Radius.card : Radius.chip }

    private var foreground: Color {
        guard isOn else { return Palette.ink }
        return tone == .allergy ? Palette.danger : Palette.onBrand
    }

    private var fill: Color {
        isOn && tone == .plain ? Palette.brand : Palette.card
    }

    private var border: Color {
        guard isOn else { return Palette.line }
        return tone == .allergy ? Palette.danger : Palette.brand
    }
}

#if DEBUG
#Preview {
    @Previewable @State var on = true
    @Previewable @State var off = false
    PreviewPair {
        ChoiceChip("Vegetarian", isOn: $on, tone: .plain)
        ChoiceChip("Nuts", isOn: $on, tone: .allergy)
        ChoiceChip("Dairy", isOn: $off, tone: .allergy)
    }
}
#endif
