import SwiftUI

/// A one-line field on a card.
struct FieldCard: View {
    private let prompt: String
    @Binding private var text: String
    private let label: String
    private let isFocused: FocusState<Bool>.Binding

    init(_ prompt: String, text: Binding<String>, label: String, isFocused: FocusState<Bool>.Binding) {
        self.prompt = prompt
        _text = text
        self.label = label
        self.isFocused = isFocused
    }

    var body: some View {
        TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Palette.mute))
            .focused(isFocused)
            // Otherwise VoiceOver reads the shorter prompt.
            .accessibilityLabel(label)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
            .fieldCard(isFocused: isFocused)
    }
}

extension View {
    /// The card a one-line field sits on.
    func fieldCard(isFocused: FocusState<Bool>.Binding) -> some View {
        padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .frame(minHeight: 50)
            .background(Palette.card, in: .rect(cornerRadius: Radius.card))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card)
                    .strokeBorder(Palette.track)
            }
            // The field itself is one line high. A tap anywhere on the card reaches it.
            .contentShape(.rect(cornerRadius: Radius.card))
            .onTapGesture { isFocused.wrappedValue = true }
    }
}
