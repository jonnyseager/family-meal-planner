/// Seven values, Monday to Sunday. Without `weekend`, every day gets `weekday`.
func week<T>(_ weekday: T, weekend: T? = nil) -> [T] {
    (0..<7).map { $0 < 5 ? weekday : weekend ?? weekday }
}
