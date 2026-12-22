/// Someone in the family, as shown by their initial.
struct FamilyPerson: Hashable, Sendable {
    let name: String
    /// 0-based place in the whole family. It decides their colour in every list.
    let index: Int
}
