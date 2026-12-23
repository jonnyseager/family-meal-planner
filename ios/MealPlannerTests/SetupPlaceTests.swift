import Testing
@testable import MealPlanner

struct SetupPlaceTests {
    @Test func theTagNamesOneAndCountsMore() {
        #expect(allergyTag([]) == nil)
        #expect(allergyTag([.nuts]) == "Nuts")
        #expect(allergyTag([.nuts, .dairy, .egg]) == "3 allergies")
    }

    @Test func voiceOverHearsEveryAllergy() {
        #expect(placeDescription(DraftPerson(name: "Sam", isMe: true)) == "Sam, you, teen or adult, no allergies")
        #expect(placeDescription(DraftPerson(name: "Leo", age: .y, allergies: [.nuts]))
            == "Leo, age 4 to 6, allergies: nuts")
        #expect(placeDescription(DraftPerson(name: "Noah", age: .o, allergies: [.sesame, .gluten]))
            == "Noah, age 11 to 14, allergies: gluten, sesame")
        #expect(placeDescription(DraftPerson(name: "  "))
            == "Someone with no name yet, teen or adult, no allergies")
    }
}
