import Testing
@testable import MealPlanner

struct CodeFieldTests {
    @Test(arguments: [("123 456", "123456"), ("Your code is 123-456.", "123456"), ("1234567", "123456"),
                      ("12\u{200D}3", "123"), ("\u{0661}\u{0662}", ""), ("", "")])
    func emailCode(raw: String, want: String) {
        #expect(CodeField.clean(raw, for: .email) == want)
    }

    // O and 0 are never in a real code, but what someone types has to appear.
    @Test(arguments: [("k7m2pq", "K7M2PQ"), ("K7M-2PQ", "K7M2PQ"), ("o0o0o0", "O0O0O0"), ("K7M2PQR", "K7M2PQ"),
                      ("mealplanner://join/K7M2PQ", "K7M2PQ"), (" mealplanner://join/k7m2pq\n", "K7M2PQ")])
    func inviteCode(raw: String, want: String) {
        #expect(CodeField.clean(raw, for: .invite) == want)
    }

    // A paste lands after whatever is in the boxes already, and may bring the words around the link.
    @Test(arguments: ["K7mealplanner://join/M2PQRS", "Join us: MealPlanner://join/m2pqrs today"])
    func inviteLinkAmongOtherText(raw: String) {
        #expect(CodeField.clean(raw, for: .invite) == "M2PQRS")
    }
}
