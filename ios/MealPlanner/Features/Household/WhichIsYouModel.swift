import Foundation
import Observation

/// Lets an adult who has just joined say which person in the family they are.
@Observable @MainActor
final class WhichIsYouModel {
    enum List: Equatable {
        case loading
        /// The adults, who may be none.
        case loaded([MemberSummary])
        case failed(String)
    }

    private(set) var list = List.loading
    private(set) var error: String?
    /// The person being linked.
    private(set) var pickingID: UUID?

    private let app: AppModel
    private var isLoading = false

    init(app: AppModel) {
        self.app = app
    }

    /// What VoiceOver calls a person's row: what is happening while they are being linked.
    func label(for member: MemberSummary) -> String {
        pickingID == member.id ? "Choosing \(member.name)" : member.name
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        list = .loading
        do {
            list = .loaded(try await app.households.members().filter { $0.age == .a })
        } catch is CancellationError {
            // The screen went away. It loads again if it comes back.
        } catch {
            list = .failed(ServiceError.from(error).message)
        }
    }

    func pick(_ member: MemberSummary) async {
        guard pickingID == nil else { return }
        error = nil
        pickingID = member.id
        defer { pickingID = nil }
        do {
            try await app.households.linkMe(to: member.id)
        } catch is CancellationError {
            return
        } catch {
            self.error = ServiceError.from(error).message
            return
        }
        await app.refresh()
        // Still here: the link was made, but could not be read back. Picking again tries again.
        if app.phase == .pickMe { error = app.loadError }
    }

    func notOnList() {
        guard pickingID == nil else { return }
        app.joinedThisSession = false
    }
}
