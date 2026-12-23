import Testing
import Foundation
@testable import MealPlanner

struct SetupDraftTests {
    @Test func suggestedBudgetForTwoAdultsAndTwoKids() {
        var d = SetupDraft(); d.people = [.init(age: .a), .init(age: .a), .init(age: .c), .init(age: .y)]
        #expect(d.suggestedBudget == 65)
    }

    @Test func suggestedBudgetHasAFloor() {
        var d = SetupDraft(); d.people = [.init(age: .t)]
        #expect(d.suggestedBudget == 25)
    }

    @Test func lunchAwayMeansWeekendLunchOnly() {
        var d = SetupDraft(); d.people = [.init(name: "Mia", age: .c, lunchAway: true, snacks: 2)]
        let row = d.memberRows()[0]
        #expect(row.sched.lunch == [false, false, false, false, false, true, true])
        #expect(row.sched.snacks == Array(repeating: 2, count: 7))
    }

    @Test func memberRowEncodesForFinishSetup() throws {
        var d = SetupDraft(); d.people = [.init(name: " Leo ", age: .y, allergies: [.nuts, .dairy])]
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d.memberRows())) as! [[String: Any]]
        #expect(json[0]["age"] as? String == "y")
        #expect(json[0]["allergies"] as? [String] == ["dairy", "nuts"])
        #expect(json[0]["diet"] as? String == "all")
        #expect(json[0]["name"] as? String == "Leo")
        #expect(Set(json[0].keys) == ["name", "age", "diet", "allergies", "dislikes", "sched", "fixed"])
    }

    @Test func scheduleAndFixedMealsEncodeForFinishSetup() throws {
        var d = SetupDraft(); d.people = [.init(name: "Sam", vegetarian: true)]
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d.memberRows())) as! [[String: Any]]
        let sched = try #require(json[0]["sched"] as? [String: Any])
        #expect(Set(sched.keys) == ["breakfast", "lunch", "dinner", "snacks"])
        for meal in ["breakfast", "lunch", "dinner"] {
            #expect(sched[meal] as? [Bool] == Array(repeating: true, count: 7))
        }
        #expect(sched["snacks"] as? [Int] == Array(repeating: 1, count: 7))
        #expect(json[0]["fixed"] as? [String: String] == ["breakfast": "", "lunch": "", "dinner": "", "snack": ""])
        #expect(json[0]["diet"] as? String == "veg")
    }

    // The members table rejects any other value, which rolls back the whole of finish_setup.
    @Test func rawValuesMatchTheMembersTable() {
        #expect(AgeBand.allCases.map(\.rawValue) == ["t", "y", "c", "o", "a"])
        #expect(Allergen.allCases.map(\.rawValue) == ["gluten", "dairy", "egg", "fish", "nuts", "sesame", "soy"])
    }

    @Test func blankNameBecomesSomeone() {
        var d = SetupDraft(); d.people = [.init(name: "  ")]
        #expect(d.memberRows()[0].name == "Someone")
    }

    @Test func familyStepNeedsNames() {
        var d = SetupDraft(); d.people = [.init(name: "  ")]
        #expect(!d.canLeaveFamilyStep)
    }

    @Test func familyStepNeedsSomeone() {
        #expect(!SetupDraft().canLeaveFamilyStep)
    }

    @Test func onlyAnAdultCanBeMe() {
        var d = SetupDraft(); d.people = [.init(name: "Leo", age: .y, isMe: true)]
        #expect(!d.canLeaveFamilyStep)
    }

    @Test func onlyOnePersonCanBeMe() {
        var d = SetupDraft(); d.people = [.init(name: "Sam", isMe: true), .init(name: "Alex")]
        #expect(d.canLeaveFamilyStep)
        d.people[1].isMe = true
        #expect(!d.canLeaveFamilyStep)
    }

    @Test func meIndexIsThePositionInMemberRows() {
        var d = SetupDraft(); d.people = [.init(name: "Mia", age: .c), .init(name: "Sam", isMe: true)]
        #expect(d.meIndex == 1)
        d.people[1].isMe = false
        #expect(d.meIndex == nil)
    }

    @Test func savedDraftLoadsAndClears() throws {
        let suite = "SetupDraftTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(SetupDraft.load(from: defaults) == nil)

        var d = SetupDraft()
        d.people = [.init(name: "Mia", age: .c, vegetarian: true, allergies: [.egg], dislikes: "peas",
                          lunchAway: true, snacks: 2)]
        d.together.lunch = true
        d.shop = "Aldi"
        d.budget = 60
        d.save(to: defaults)
        #expect(defaults.data(forKey: "setupDraft.v1") != nil)
        #expect(SetupDraft.load(from: defaults) == d)

        SetupDraft.clear(from: defaults)
        #expect(defaults.object(forKey: "setupDraft.v1") == nil)
        #expect(SetupDraft.load(from: defaults) == nil)
    }

    /// As it was stored before there was anything about whether the budget had been changed.
    @Test func aDraftFromAnOlderVersionStillLoads() throws {
        let suite = "SetupDraftTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stored = """
            {"people":[{"id":"6F1B7C0E-3C39-4A52-9C1B-0B6F6E1C8B11","name":"Leo","age":"y","vegetarian":false,\
            "allergies":["nuts"],"dislikes":"peas","lunchAway":true,"snacks":2,"isMe":false}],\
            "together":{"breakfast":true,"lunch":false,"dinner":true},"shop":"Aldi","budget":60}
            """
        defaults.set(Data(stored.utf8), forKey: "setupDraft.v1")
        let draft = try #require(SetupDraft.load(from: defaults))
        let leo = try #require(draft.people.first)
        #expect(leo == DraftPerson(
            id: leo.id, name: "Leo", age: .y, allergies: [.nuts], dislikes: "peas", lunchAway: true, snacks: 2
        ))
        #expect(draft.together == Together(breakfast: true, lunch: false, dinner: true))
        #expect(draft.shop == "Aldi")
        #expect(draft.budget == 60)
    }

    @Test func unreadableDraftLoadsAsNil() throws {
        let suite = "SetupDraftTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not json".utf8), forKey: "setupDraft.v1")
        #expect(SetupDraft.load(from: defaults) == nil)
    }

    // A draft edited after "that's me" was chosen must not link the account to a child.
    @Test func meIndexSkipsAChildMarkedAsMe() {
        var d = SetupDraft(); d.people = [.init(name: "Leo", age: .y, isMe: true)]
        #expect(d.meIndex == nil)
        d.people.append(.init(name: "Sam", isMe: true))
        #expect(d.meIndex == 1)
    }

    @Test(arguments: [(AgeBand.t, 0.4), (.y, 0.55), (.c, 0.7), (.o, 0.9), (.a, 1.0)])
    func portionPerAgeBand(age: AgeBand, portion: Double) {
        #expect(age.portion == portion)
    }
}
