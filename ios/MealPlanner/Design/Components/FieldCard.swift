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
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .frame(minHeight: 50)
            .background(Palette.card, in: .rect(cornerRadius: Radius.chip))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.chip)
                    .strokeBorder(Palette.line)
            }
            // The field itself is one line high. A tap anywhere on the card reaches it.
            .contentShape(.rect(cornerRadius: Radius.chip))
            .onTapGesture { isFocused.wrappedValue = true }
    }
}
