import Testing
@testable import MealPlanner

struct AppleNonceTests {
    @Test func nonceIsRandomAndTheRightLength() {
        #expect(AppleNonce.random().count == 32)
        #expect(AppleNonce.random(length: 48).count == 48)
        #expect(AppleNonce.random() != AppleNonce.random())
    }

    @Test func hashIsLowerCaseHex() {
        #expect(AppleNonce.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
