import Testing
import Foundation
@testable import MealPlanner

struct InviteCodeTests {
    @Test(arguments: [("k7m 2pq", "K7M2PQ"), ("K7M-2PQ", "K7M2PQ")]) func codeNormalises(raw: String, want: String) {
        #expect(InviteCode.normalise(raw) == want)
    }

    @Test(arguments: ["K7M2P", "K7M2PQX", "O7M2PQ", "I7M2PQ", "07M2PQ", "17M2PQ", ""]) func badCodesRejected(raw: String) {
        #expect(InviteCode.normalise(raw) == nil)
    }

    @Test func codeFromLink() {
        #expect(InviteCode.fromURL(URL(string: "mealplanner://join/k7m2pq")!) == "K7M2PQ")
        #expect(InviteCode.fromURL(URL(string: "https://evil.example/join/K7M2PQ")!) == nil)
    }

    @Test(arguments: ["mealplanner://other/K7M2PQ", "mealplanner://join/K7M2PQ/extra", "mealplanner://join",
                      "https://join/K7M2PQ"])
    func otherLinksRejected(link: String) throws {
        #expect(InviteCode.fromURL(try #require(URL(string: link))) == nil)
    }
}
