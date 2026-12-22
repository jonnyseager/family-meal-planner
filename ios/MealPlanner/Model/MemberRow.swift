/// One person as `finish_setup` reads them. Property names are the JSON keys.
struct MemberRow: Encodable, Equatable, Sendable {
    var name: String
    var age: AgeBand
    var diet: String
    var allergies: [Allergen]
    var dislikes: String
    var sched: Sched
    var fixed: Fixed
}

/// Which meals a person eats at home, Monday to Sunday, and how many snacks a day.
struct Sched: Codable, Equatable, Sendable {
    var breakfast: [Bool]
    var lunch: [Bool]
    var dinner: [Bool]
    var snacks: [Int]
}

/// Meals a person always has. Blank means no fixed choice.
struct Fixed: Codable, Equatable, Sendable {
    var breakfast = ""
    var lunch = ""
    var dinner = ""
    var snack = ""
}
