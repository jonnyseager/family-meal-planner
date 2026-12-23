import SwiftUI
import Testing
@testable import MealPlanner

struct CodeFieldTests {
    @Test(arguments: [("123 456", "123456"), ("Your code is 123-456.", "123456"), ("1234567", "123456"),
                      ("12\u{200D}3", "123"), ("\u{0661}\u{0662}", ""), ("", ""),
                      // A digit elsewhere in the sentence is not part of the code.
                      ("Your 6-digit code is 123456", "123456")])
    func emailCode(raw: String, want: String) {
        #expect(CodeField.clean(raw, for: .email) == want)
    }

    // O and 0 are never in a real code, but what someone types has to appear.
    @Test(arguments: [("k7m2pq", "K7M2PQ"), ("K7M-2PQ", "K7M2PQ"), ("o0o0o0", "O0O0O0"), ("K7M2PQR", "K7M2PQ"),
                      ("mealplanner://join/K7M2PQ", "K7M2PQ"), (" mealplanner://join/k7m2pq\n", "K7M2PQ"),
                      // A whole message copied: the code is taken from among its words.
                      ("The code is K7M2PQ", "K7M2PQ"), ("the code is k7m2pq.", "K7M2PQ"),
                      ("Use mealplanner://join/K7M2PQ.", "K7M2PQ"), ("The code is KMPQRS", "KMPQRS"),
                      ("Join us today", "JOINUS")])
    func inviteCode(raw: String, want: String) {
        #expect(CodeField.clean(raw, for: .invite) == want)
    }

    // A paste lands after whatever is in the boxes already, and may bring the words around the link.
    @Test(arguments: ["K7mealplanner://join/M2PQRS", "Join us: MealPlanner://join/m2pqrs today"])
    func inviteLinkAmongOtherText(raw: String) {
        #expect(CodeField.clean(raw, for: .invite) == "M2PQRS")
    }
}

/// The text field's delegate, on a `UITextField` with no keyboard.
@MainActor
struct CodeTextFieldTests {
    @Test func pasteOverAFullRow() {
        let field = Field(.invite, holding: "K7M2PQ")
        field.send("ABCDEF", at: NSRange(location: 6, length: 0))
        field.expect("ABCDEF")
    }

    @Test func pasteAfterTwoTypedCharacters() {
        let field = Field(.email, holding: "12")
        field.send("123456", at: NSRange(location: 2, length: 0))
        field.expect("123456")
    }

    @Test func linkPastedOverAFullRow() {
        let field = Field(.invite, holding: "K7M2PQ")
        field.send("mealplanner://join/M2PQRS", at: NSRange(location: 6, length: 0))
        field.expect("M2PQRS")
    }

    @Test func sentencePastedOverAPartFilledRow() {
        let field = Field(.invite, holding: "K7")
        field.send("The code is M2PQ7K", at: NSRange(location: 2, length: 0))
        field.expect("M2PQ7K")
    }

    @Test func rangePastTheEndIsRefused() {
        let field = Field(.invite, holding: "K7M")
        #expect(!field.asks("", at: NSRange(location: 0, length: 9)))
        field.expect("K7M")
    }

    // iOS is reported to send a space before a one-tap code, and to give up if it is refused.
    @Test(arguments: [NSRange(location: 0, length: 0), NSRange(location: 0, length: 1),
                      NSRange(location: 1, length: 0)])
    func spaceThenOneTapCode(range: NSRange) {
        let field = Field(.email, holding: "")
        #expect(field.send(" ", at: NSRange(location: 0, length: 0)))
        #expect(field.bound == "")
        field.send("123456", at: range)
        field.expect("123456")
    }

    // The same with a code already there, refused perhaps, for the new one to take its place.
    @Test func spaceThenOneTapCodeOverAFullRow() {
        let field = Field(.email, holding: "654321")
        #expect(field.send(" ", at: NSRange(location: 0, length: 6)))
        #expect(field.bound == "")
        field.send("123456", at: NSRange(location: 1, length: 0))
        field.expect("123456")
    }
}

/// The field as it is put on screen.
@MainActor
struct CodeFieldKeyboardTests {
    private struct Hosted: View {
        let kind: CodeField.Kind
        @FocusState private var isFocused: Bool

        var body: some View {
            CodeField(kind, text: .constant(""), label: "Code", isWrong: false, isFocused: $isFocused)
        }
    }

    private func textField(_ kind: CodeField.Kind) async throws -> UITextField {
        let window = try host(Hosted(kind: kind))
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        return try #require(window.first(UITextField.self))
    }

    // Keyboards that only have the digits and letters a code is made of.
    @Test func theEmailCodeHasAPadOfZeroToNine() async throws {
        let field = try await textField(.email)
        #expect(field.keyboardType == .asciiCapableNumberPad)
        #expect(field.textContentType == .oneTimeCode)
    }

    @Test func theInviteCodeHasALatinKeyboard() async throws {
        #expect(try await textField(.invite).keyboardType == .asciiCapable)
    }
}

/// A field, its coordinator and the text bound to it, doing what UIKit does with each answer.
@MainActor
private final class Field {
    private(set) var bound: String
    private let field = UITextField()
    private var coordinator: CodeTextField.Coordinator!

    init(_ kind: CodeField.Kind, holding text: String) {
        bound = text
        field.text = text
        coordinator = CodeTextField.Coordinator(CodeTextField(
            kind: kind, text: Binding(get: { self.bound }, set: { self.bound = $0 }), label: "Code",
            isDrawn: false, onSubmit: {}))
    }

    func asks(_ string: String, at range: NSRange) -> Bool {
        coordinator.textField(field, shouldChangeCharactersIn: range, replacementString: string)
    }

    @discardableResult
    func send(_ string: String, at range: NSRange) -> Bool {
        let allowed = asks(string, at: range)
        if allowed {
            field.text = (field.text! as NSString).replacingCharacters(in: range, with: string)
            coordinator.changed(field)
        }
        return allowed
    }

    func expect(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(field.text == text, sourceLocation: sourceLocation)
        #expect(bound == text, sourceLocation: sourceLocation)
    }
}
