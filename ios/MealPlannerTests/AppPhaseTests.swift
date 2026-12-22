import Foundation
import Testing
@testable import MealPlanner

func summary(memberCount: Int, myMemberID: UUID? = nil) -> HouseholdSummary {
    HouseholdSummary(id: UUID(), name: "Our family", memberCount: memberCount, myMemberID: myMemberID)
}

struct AppPhaseTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let signedIn: Bool?
        let household: HouseholdSummary?
        let joined: Bool
        let want: AppPhase
        var testDescription: String {
            "\(String(describing: signedIn)) \(String(describing: household?.memberCount)) joined \(joined) -> \(want)"
        }
    }

    static let rows = [
        Row(signedIn: nil, household: nil, joined: false, want: .loading),
        Row(signedIn: nil, household: summary(memberCount: 3), joined: true, want: .loading),
        Row(signedIn: false, household: nil, joined: false, want: .signedOut),
        Row(signedIn: false, household: summary(memberCount: 3), joined: true, want: .signedOut),
        Row(signedIn: true, household: nil, joined: false, want: .needsHousehold),
        Row(signedIn: true, household: nil, joined: true, want: .needsHousehold),
        // Force-quit between creating the household and finishing setup.
        Row(signedIn: true, household: summary(memberCount: 0), joined: false, want: .setup),
        Row(signedIn: true, household: summary(memberCount: 0), joined: true, want: .setup),
        Row(signedIn: true, household: summary(memberCount: 3), joined: true, want: .pickMe),
        Row(signedIn: true, household: summary(memberCount: 3), joined: false, want: .ready),
        Row(signedIn: true, household: summary(memberCount: 3, myMemberID: UUID()), joined: true, want: .ready),
    ]

    @Test(arguments: rows)
    func phase(row: Row) {
        #expect(appPhase(signedIn: row.signedIn, household: row.household, joined: row.joined) == row.want)
    }
}
