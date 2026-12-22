/// Age bands. Raw values are what the members table accepts.
enum AgeBand: String, CaseIterable, Codable, Sendable {
    case t, y, c, o, a

    var label: String {
        switch self {
        case .t: "Toddler (1 to 3)"
        case .y: "Child (4 to 6)"
        case .c: "Child (7 to 10)"
        case .o: "Child (11 to 14)"
        case .a: "Teen or adult"
        }
    }

    var short: String {
        switch self {
        case .t: "Toddler"
        case .y: "Age 4 to 6"
        case .c: "Age 7 to 10"
        case .o: "Age 11 to 14"
        case .a: "Teen or adult"
        }
    }

    /// Share of an adult portion.
    var portion: Double {
        switch self {
        case .t: 0.4
        case .y: 0.55
        case .c: 0.7
        case .o: 0.9
        case .a: 1
        }
    }
}
