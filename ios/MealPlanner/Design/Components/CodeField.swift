import SwiftUI

/// Six boxes for a code: a drawing over one ordinary text field, which does the typing, pasting
/// and one-tap filling. At accessibility text sizes, the field alone on a card.
///
/// The field is UIKit's: SwiftUI's drops the next character when what was typed is rewritten, as
/// lower case is here. So `kind` chooses the keyboard, and SwiftUI's `.onSubmit` does not reach
/// it: pass `onSubmit` instead. `.disabled` works as usual.
struct CodeField: View {
    enum Kind { case email, invite }

    nonisolated fileprivate static let length = 6

    private let kind: Kind
    @Binding private var text: String
    private let label: String
    private let isWrong: Bool
    private let isFocused: FocusState<Bool>.Binding
    private let onSubmit: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        _ kind: Kind,
        text: Binding<String>,
        label: String,
        isWrong: Bool,
        isFocused: FocusState<Bool>.Binding,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.kind = kind
        _text = text
        self.label = label
        self.isWrong = isWrong
        self.isFocused = isFocused
        self.onSubmit = onSubmit
    }

    /// What the boxes can show: at most six characters.
    nonisolated static func clean(_ raw: String, for kind: Kind) -> String {
        if kind == .invite, let code = linkedCode(in: raw) ?? InviteCode.amongWords(raw) { return code }
        if kind == .email, let code = sixDigitRun(in: raw) { return code }
        // By scalar: an invisible joiner is part of one character with the digit before it.
        let kept = raw.unicodeScalars.map(Character.init)
            .filter { $0.isASCII && ($0.isNumber || kind == .invite && $0.isLetter) }
        return String(kept.prefix(length)).uppercased()
    }

    /// The first run of exactly six digits, so that another digit in a sentence is left out.
    nonisolated private static func sixDigitRun(in raw: String) -> String? {
        raw.unicodeScalars.split { !("0"..."9").contains($0) }
            .first { $0.count == length }
            .map { String($0) }
    }

    /// The code from an invite link anywhere in the text, as a paste may bring it.
    nonisolated private static func linkedCode(in raw: String) -> String? {
        guard let start = raw.range(of: "mealplanner://", options: .caseInsensitive),
              let link = raw[start.lowerBound...].split(whereSeparator: \.isWhitespace).first,
              let url = URL(string: String(link)) else { return nil }
        return InviteCode.fromURL(url)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                field(isDrawn: true)
                    .fieldCard(isFocused: isFocused)
            } else {
                boxes
                    .accessibilityHidden(true)
                    // The real field covers the boxes and the gaps, unseen.
                    .overlay { field(isDrawn: false) }
            }
        }
        // The field never holds a character that the boxes don't show.
        .onChange(of: text, initial: true) {
            let cleaned = Self.clean(text, for: kind)
            if cleaned != text { text = cleaned }
        }
    }

    private func field(isDrawn: Bool) -> some View {
        CodeTextField(kind: kind, text: $text, label: label, isDrawn: isDrawn, onSubmit: onSubmit)
        .focused(isFocused)
    }

    private var boxes: some View {
        let characters = Array(Self.clean(text, for: kind))
        return HStack(spacing: Space.s) {
            ForEach(0..<Self.length, id: \.self) { index in
                box(index < characters.count ? String(characters[index]) : " ",
                    isNext: isFocused.wrappedValue && index == characters.count)
            }
        }
    }

    private func box(_ character: String, isNext: Bool) -> some View {
        let (colour, width): (Color, CGFloat) = isWrong ? (Palette.danger, 1.5)
            : isNext ? (Palette.brand, 2.5) : (Palette.track, 1)
        return Text(character)
            .font(.codeFigure)
            .foregroundStyle(Palette.ink)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Palette.card, in: .rect(cornerRadius: Radius.codeBox))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.codeBox)
                    .strokeBorder(colour, lineWidth: width)
            }
    }
}

/// A text field that cleans what arrives before showing it, and keeps the cursor at the end.
struct CodeTextField: UIViewRepresentable {
    let kind: CodeField.Kind
    @Binding var text: String
    let label: String
    /// False when the boxes are the drawing, and the field's own words and cursor are unseen.
    let isDrawn: Bool
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = NoUndoTextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        switch kind {
        case .email:
            // 0 to 9 whatever the phone's own digits are: nothing else is kept.
            field.keyboardType = .asciiCapableNumberPad
            field.textContentType = .oneTimeCode
        case .invite:
            // Likewise the Latin letters.
            field.keyboardType = .asciiCapable
            field.autocapitalizationType = .allCharacters
            field.returnKeyType = .join
        }
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        // Otherwise a long line of large text widens the screen.
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        let cleaned = CodeField.clean(text, for: kind)
        // A space waiting for its one-tap code is left where it is.
        if field.text != cleaned, !(cleaned.isEmpty && isAwaitingCode(field.text ?? "")) {
            field.text = cleaned
        }
        field.accessibilityLabel = label
        field.isEnabled = context.environment.isEnabled
        field.textColor = isDrawn ? UIColor(Palette.ink) : .clear
        field.tintColor = isDrawn ? UIColor(Palette.brand) : .clear
        field.attributedPlaceholder = isDrawn
            ? NSAttributedString(
                string: kind == .email ? "Code" : "Invite code",
                attributes: [.foregroundColor: UIColor(Palette.mute)])
            : nil
    }

    /// All the room offered, so that a long press anywhere on the boxes offers Paste.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        let own = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? own.width, height: isDrawn ? own.height : proposal.height ?? own.height)
    }

    /// An email field holding only the space iOS is reported to send ahead of a one-tap code.
    private func isAwaitingCode(_ text: String) -> Bool {
        kind == .email && !text.isEmpty && text.allSatisfy(\.isWhitespace)
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: CodeTextField

        init(_ parent: CodeTextField) { self.parent = parent }

        func textField(
            _ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String
        ) -> Bool {
            let current = (field.text ?? "") as NSString
            // Undo after a refused paste can ask for more than there is, which would crash.
            guard NSMaxRange(range) <= current.length else { return false }
            let proposed = current.replacingCharacters(in: range, with: string)
            // Refused, a space ahead of a one-tap code would lose the code.
            if parent.isAwaitingCode(proposed) { return true }
            // A whole code, typed in one go or pasted, replaces what was there.
            let arriving = CodeField.clean(string, for: parent.kind)
            let cleaned = arriving.count == CodeField.length ? arriving : CodeField.clean(proposed, for: parent.kind)
            guard cleaned != proposed else { return true }
            if cleaned != field.text {
                field.text = cleaned
                changed(field)
            }
            return false
        }

        @objc func changed(_ field: UITextField) {
            // Cleaned: a space let through ahead of a one-tap code is not part of the text.
            parent.text = CodeField.clean(field.text ?? "", for: parent.kind)
        }

        // A tap puts the cursor where it lands, and Delete would then miss the last character.
        // A selection is left alone, for Select All and then Paste.
        func textFieldDidChangeSelection(_ field: UITextField) {
            guard let selection = field.selectedTextRange, selection.isEmpty,
                  field.compare(selection.start, to: field.endOfDocument) != .orderedSame else { return }
            field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
    }
}

/// Without undo history: other developers report that undoing a rewritten paste can crash,
/// without asking the delegate first. It has not been reproduced here.
private final class NoUndoTextField: UITextField {
    override var undoManager: UndoManager? { nil }
    // No three-finger swipe to undo.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }
}
