import SwiftUI

/// A one-line field on a card.
struct FieldCard: View {
    static let height: CGFloat = 50

    private let prompt: String
    @Binding private var text: String
    private let label: String
    private let isBesideChip: Bool
    private let isFocused: FocusState<Bool>.Binding

    /// `isBesideChip` is as tall as a `ChoiceChip`, with its corners and smaller words.
    init(
        _ prompt: String, text: Binding<String>, label: String, isBesideChip: Bool = false,
        isFocused: FocusState<Bool>.Binding
    ) {
        self.prompt = prompt
        _text = text
        self.label = label
        self.isBesideChip = isBesideChip
        self.isFocused = isFocused
    }

    var body: some View {
        TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Palette.mute))
            .focused(isFocused)
            // Otherwise VoiceOver reads the shorter prompt.
            .accessibilityLabel(label)
            .font(isBesideChip ? .system(.subheadline) : .bodyText)
            .foregroundStyle(Palette.ink)
            .fieldCard(isBesideChip: isBesideChip, isFocused: isFocused)
    }
}

extension View {
    /// The card a one-line field sits on.
    func fieldCard(isBesideChip: Bool = false, isFocused: FocusState<Bool>.Binding) -> some View {
        let radius = isBesideChip ? Radius.chip : Radius.card
        return padding(.horizontal, isBesideChip ? Space.m : Space.l)
            .padding(.vertical, isBesideChip ? Space.s : Space.m)
            .frame(minHeight: isBesideChip ? 44 : FieldCard.height)
            .background(Palette.card, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(Palette.track)
            }
            // The field itself is one line high. A tap anywhere on the card reaches it.
            .contentShape(.rect(cornerRadius: radius))
            .onTapGesture { isFocused.wrappedValue = true }
    }
}
