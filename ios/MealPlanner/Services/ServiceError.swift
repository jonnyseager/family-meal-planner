import Foundation
import Supabase

/// What can go wrong talking to the backend, in words a parent can act on.
enum ServiceError: Error, Equatable {
    case codeDoesNotWork
    /// Too many wrong invite codes.
    case tooManyAttempts
    case emailCodeDoesNotWork
    /// The sign-in service is rate limiting.
    case tooManyRequests
    case alreadyInHousehold
    case alreadySetUp
    case notSignedIn
    case offline
    /// Carries the detail for debugging. It is never shown.
    case unexpected(String)

    /// No answer from a slow connection is the same to a parent as having none.
    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .cannotFindHost, .dnsLookupFailed,
        .timedOut, .cannotConnectToHost,
    ]

    static func from(_ error: Error) -> ServiceError {
        switch error {
        case let error as ServiceError:
            error
        case let error as PostgrestError:
            switch error.message {
            case "too_many_attempts": .tooManyAttempts
            case "already_in_household": .alreadyInHousehold
            case "already_set_up": .alreadySetUp
            case "no_auth": .notSignedIn
            // Not `details`, which can quote the row that was refused.
            default: .unexpected([error.code, error.message].compactMap { $0 }.joined(separator: " "))
            }
        case let error as URLError where offlineCodes.contains(error.code):
            .offline
        case AuthError.sessionMissing, AuthError.refreshDiscarded:
            .notSignedIn
        case let error as AuthError:
            switch error.errorCode {
            // The server's one code for an email code that is wrong or out of date.
            case .otpExpired: .emailCodeDoesNotWork
            case .overEmailSendRateLimit, .overRequestRateLimit: .tooManyRequests
            // The message only: the whole value holds the server's response.
            default: .unexpected(error.message)
            }
        default:
            .unexpected(String(describing: error))
        }
    }

    var message: String {
        switch self {
        case .codeDoesNotWork: "That code doesn't work. Check it, or ask for a new one."
        case .tooManyAttempts: "Too many tries. Wait an hour and try again."
        case .alreadyInHousehold: "You're already in a household."
        case .alreadySetUp: "Your family is already set up."
        case .notSignedIn: "You're signed out. Sign in to carry on."
        case .offline: "You're offline. Check your connection and try again."
        case .emailCodeDoesNotWork: "That code didn't work. Check the email or send a new one."
        case .tooManyRequests: "Too many tries. Wait a few minutes and try again."
        case .unexpected: "Something went wrong. Try again."
        }
    }
}

/// Runs a backend call so that it only ever throws `ServiceError`, or `CancellationError`
/// when the task was cancelled, which is not something to tell anyone about.
func serviceCall<T>(_ body: () async throws -> T) async throws -> T {
    do {
        return try await body()
    } catch is CancellationError {
        throw CancellationError()
    } catch let error as URLError where error.code == .cancelled {
        throw CancellationError()
    } catch {
        throw ServiceError.from(error)
    }
}
