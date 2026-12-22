/// Where the app is. One screen, or set of screens, each.
enum AppPhase: Equatable {
    case loading, signedOut, needsHousehold, setup, pickMe, ready
}

/// `signedIn` is nil until the stored session has been read. `household` must be what the server
/// last said, never a gap while it is being asked. `joined` is true for an adult who has just
/// joined someone else's household.
func appPhase(signedIn: Bool?, household: HouseholdSummary?, joined: Bool) -> AppPhase {
    guard let signedIn else { return .loading }
    guard signedIn else { return .signedOut }
    guard let household else { return .needsHousehold }
    // Setup was never finished, such as when the app was closed part way through.
    if household.memberCount == 0 { return .setup }
    return joined && household.myMemberID == nil ? .pickMe : .ready
}
