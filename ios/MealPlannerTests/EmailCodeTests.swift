import Testing
@testable import MealPlanner

struct EmailCodeTests {
    @Test(arguments: [("123 456", "123456"), ("123-456", "123456"), (" 123456\n", "123456"),
                      ("123456", "123456"), ("123\u{2013}456", "123456")])
    func pastedCodeKeepsItsDigits(raw: String, want: String) {
        #expect(normaliseEmailCode(raw) == want)
    }

    @Test(arguments: ["12345", "1234567", "", "abcdef", "\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}"])
    func anythingButSixDigitsIsRejected(raw: String) {
        #expect(normaliseEmailCode(raw) == nil)
    }
}
