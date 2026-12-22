/// Raw values are what the members table accepts. Case order is the saved order.
enum Allergen: String, CaseIterable, Codable, Sendable {
    case gluten, dairy, egg, fish, nuts, sesame, soy

    var label: String { rawValue.capitalized }
}
