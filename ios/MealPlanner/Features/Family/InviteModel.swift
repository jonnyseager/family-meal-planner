import Foundation
import Observation

/// The code that lets one more adult into the household. Only `make` ever makes one, as that stops the
/// one before it from working, which may be in a partner's messages already.
@Observable @MainActor
final class InviteModel {
    enum State: Equatable {
        /// The server has not said yet.
        case reading
        /// Which code works is not known, and why. There may well be one.
        case unreadable(String)
        /// The server has said that there isn't one.
        case noCode
        case code(Invite)
    }

    private(set) var state = State.reading
    /// The newest read has not answered yet.
    private(set) var isReading = false
    var isMaking: Bool { making != nil }

    private let app: AppModel
    private var making: Task<Void, Never>?
    /// The last time one was made and it failed.
    private var failure: (old: String?, why: String)?
    /// Only the newest read may change anything, and none that began before a code was made.
    private var latestRead = 0

    init(app: AppModel) {
        self.app = app
    }

    /// Why there is no new code, for as long as there isn't one.
    var error: String? {
        switch state {
        case .noCode: failure?.why
        case .code(let invite): invite.code == failure?.old ? failure?.why : nil
        case .reading, .unreadable: nil
        }
    }

    /// Each time the sheet comes up. The code from last time is not shown until it has been read again:
    /// another adult may have made a new one since.
    func open() async {
        if !isMaking {
            state = .reading
            failure = nil
        }
        await read()
    }

    /// Asks which code works now. What is shown stays until there is an answer.
    func read() async {
        // Asked now it could still be the old one, which is about to stop.
        if let making { return await making.value }
        latestRead += 1
        let read = latestRead
        isReading = true
        defer { if read == latestRead { isReading = false } }
        do {
            let invite = try await app.households.currentInvite()
            guard read == latestRead else { return }
            show(invite)
        } catch is CancellationError {
            // The sheet went away. It reads again when it comes back.
        } catch {
            guard read == latestRead else { return }
            let failure = ServiceError.from(error)
            await readHousehold(after: failure)
            // There may be a newer one by now.
            guard read == latestRead else { return }
            state = .unreadable(failure.message)
        }
    }

    /// Makes a code, and stops the one there was. One at a time, and it goes on if the sheet is closed.
    ///
    /// The sheet can have been open for hours when it says that there is none, so it is asked once more. If
    /// another adult has made one, that is shown, and none is made.
    func make() async {
        if let making { return await making.value }
        let old: String?
        switch state {
        case .noCode where !isReading: old = nil
        case .code(let invite): old = invite.code
        // Not while there may be one that nobody here has seen. Another adult may have made one since it was
        // last read, so not while it is read again either.
        case .noCode, .reading, .unreadable: return
        }
        let task = Task { await replace(old) }
        making = task
        await task.value
    }

    private func replace(_ old: String?) async {
        defer { making = nil }
        failure = nil
        latestRead += 1
        isReading = false
        if old == nil {
            guard await look(), state == .noCode else { return }
        }
        do {
            state = .code(try await app.households.makeInvite())
        } catch {
            let why = ServiceError.from(error)
            failure = (old, why.message)
            // The server may have made it, and stopped the old one, before the reply was lost.
            if await look() { await readHousehold(after: why) }
        }
    }

    /// Shows what the server has now, or why that is not known.
    /// - Returns: Whether it is known.
    private func look() async -> Bool {
        do {
            show(try await app.households.currentInvite())
            return true
        } catch {
            let failure = ServiceError.from(error)
            await readHousehold(after: failure)
            state = .unreadable(failure.message)
            return false
        }
    }

    /// They may be out of the household on another device, or signed out. Then no try can work, and reading it
    /// takes the app to the right screen. With no connection it would fail too.
    private func readHousehold(after failure: ServiceError) async {
        if failure != .offline { await app.refresh() }
    }

    private func show(_ invite: Invite?) {
        state = invite.map(State.code) ?? .noCode
    }
}

/// The last day the code works, as in "Thursday 31 December": the day on which it runs out where the
/// phone is. In UK English like the rest of the app, whatever the phone is set to.
func lastDay(of invite: Invite, in timeZone: TimeZone = .current) -> String {
    invite.expiresAt.formatted(Date.VerbatimFormatStyle(
        format: "\(weekday: .wide) \(day: .defaultDigits) \(month: .wide)",
        locale: Locale(identifier: "en_GB"),
        timeZone: timeZone,
        calendar: Calendar(identifier: .gregorian)
    ))
}

/// What is sent to the other adult. The link comes last with nothing after it, as a full stop would be
/// taken for part of it.
func inviteMessage(_ invite: Invite, in timeZone: TimeZone = .current) -> String {
    """
    Join our household on Meal Planner with the code \(invite.code). It works until \(lastDay(of: invite, in: timeZone)).

    If you have the app, this link opens it: mealplanner://join/\(invite.code)
    """
}
