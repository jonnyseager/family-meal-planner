import Testing
import Foundation
import Supabase
@testable import MealPlanner

struct ServiceErrorTests {
    @Test(arguments: [
        ("too_many_attempts", ServiceError.tooManyAttempts),
        ("already_in_household", .alreadyInHousehold),
        ("already_set_up", .alreadySetUp),
        ("no_auth", .notSignedIn),
    ])
    func databaseMessagesMap(message: String, want: ServiceError) {
        #expect(ServiceError.from(PostgrestError(message: message)) == want)
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
                      .cannotFindHost, .dnsLookupFailed, .timedOut, .cannotConnectToHost])
    func lostConnectionIsOffline(code: URLError.Code) {
        #expect(ServiceError.from(URLError(code)) == .offline)
    }

    @Test func missingSessionIsNotSignedIn() {
        #expect(ServiceError.from(AuthError.sessionMissing) == .notSignedIn)
    }

    // The session this call was made for has gone, or been replaced, while it was refreshing.
    @Test func aDiscardedRefreshIsNotSignedIn() {
        #expect(ServiceError.from(AuthError.refreshDiscarded) == .notSignedIn)
    }

    @Test func aServiceErrorPassesThrough() {
        #expect(ServiceError.from(ServiceError.codeDoesNotWork) == .codeDoesNotWork)
    }

    @Test func anythingElseIsUnexpectedAndKeepsTheDetailOutOfTheMessage() {
        let error = ServiceError.from(PostgrestError(details: "private row", code: "23514", message: "bad_me"))
        #expect(error == .unexpected("23514 bad_me"))
        #expect(error.message == "Something went wrong. Try again.")
        guard case .unexpected = ServiceError.from(URLError(.badServerResponse)) else {
            Issue.record("a bad answer should be unexpected")
            return
        }
    }

    @Test(arguments: [
        (ServiceError.codeDoesNotWork, "That code doesn't work. Check it, or ask for a new one."),
        (.tooManyAttempts, "Too many tries. Wait an hour and try again."),
        (.alreadyInHousehold, "You're already in a household."),
        (.alreadySetUp, "Your family is already set up."),
        (.notSignedIn, "You're signed out. Sign in to carry on."),
        (.emailCodeDoesNotWork, "That code didn't work. Check the email or send a new one."),
        (.tooManyRequests, "Too many tries. Wait a few minutes and try again."),
        (.offline, "You're offline. Check your connection and try again."),
        (.unexpected("detail"), "Something went wrong. Try again."),
    ])
    func messages(error: ServiceError, want: String) {
        #expect(error.message == want)
        #expect(!error.message.contains("\u{2014}"))
    }

    @Test func serviceCallThrowsServiceErrors() async {
        await #expect(throws: ServiceError.offline) {
            try await serviceCall { throw URLError(.notConnectedToInternet) }
        }
    }

    // A screen that goes away mid-request must not show "Something went wrong".
    @Test func cancellationStaysCancellation() async {
        await #expect(throws: CancellationError.self) {
            try await serviceCall { throw CancellationError() }
        }
        await #expect(throws: CancellationError.self) {
            try await serviceCall { throw URLError(.cancelled) }
        }
    }
}
