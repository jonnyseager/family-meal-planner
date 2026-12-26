import Foundation

struct DraftPerson: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name = ""
    var age: AgeBand = .a
    var vegetarian = false
    var allergies: Set<Allergen> = []
    var dislikes = ""
    var lunchAway = false
    var snacks = 1
    var isMe = false

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Which meals the household eats together.
struct Together: Codable, Equatable, Sendable {
    var breakfast: Bool
    var lunch: Bool
    var dinner: Bool
}

/// The answers given so far during family setup.
/// Holds allergy data, so call `clear` once setup has finished.
struct SetupDraft: Codable, Equatable, Sendable {
    var people: [DraftPerson] = []
    var together = Together(breakfast: false, lunch: false, dinner: true)
    var shop: String?
    var budget: Int?
    /// The parent has changed the budget, so it stays as they left it. Until then it follows the
    /// family. Nil in a draft stored before this was kept: nobody knows, so that one stays too.
    var isBudgetChanged: Bool?

    /// About £20 an adult portion a week, to the nearest £5, never under £25.
    var suggestedBudget: Int {
        let portions = people.reduce(0) { $0 + $1.age.portion }
        return max(25, Int((portions * 20 / 5).rounded()) * 5)
    }

    var canLeaveFamilyStep: Bool {
        !people.isEmpty
            && people.allSatisfy { !$0.trimmedName.isEmpty && (!$0.isMe || $0.age == .a) }
            && people.filter(\.isMe).count <= 1
    }

    /// Position of the signed-in adult in `memberRows()`.
    var meIndex: Int? { people.firstIndex { $0.isMe && $0.age == .a } }

    func memberRows() -> [MemberRow] {
        people.map { person in
            MemberRow(
                name: person.trimmedName.isEmpty ? "Someone" : person.trimmedName,
                age: person.age,
                diet: person.vegetarian ? "veg" : "all",
                allergies: Allergen.allCases.filter(person.allergies.contains),
                dislikes: person.dislikes,
                sched: Sched(
                    breakfast: week(true),
                    lunch: person.lunchAway ? week(false, weekend: true) : week(true),
                    dinner: week(true),
                    snacks: week(person.snacks)
                ),
                fixed: Fixed()
            )
        }
    }
}

extension SetupDraft {
    private static let storageKey = "setupDraft.v1"

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    /// Nil when nothing is saved or the saved data can't be read.
    static func load(from defaults: UserDefaults = .standard) -> SetupDraft? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(SetupDraft.self, from: data)
    }

    /// Whether anything is stored, even if it can no longer be read.
    static func isSaved(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: storageKey) != nil
    }

    static func clear(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    /// Clears what is stored and returns it as it was, readable or not. Nil when there was nothing.
    static func takeOff(_ defaults: UserDefaults) -> Data? {
        let stored = defaults.data(forKey: storageKey)
        clear(from: defaults)
        return stored
    }

    /// Stores what `takeOff` returned.
    static func putBack(_ stored: Data, on defaults: UserDefaults) {
        defaults.set(stored, forKey: storageKey)
    }
}
