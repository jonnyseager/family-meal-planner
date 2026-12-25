import Foundation
import Observation

/// Lets an adult say which person in the family they are: when they have just joined, or later on the
/// Family tab.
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
    /// The person last tapped.
    private var picked: UUID?

    init(app: AppModel) {
        self.app = app
    }

    /// The household says they are the person they tapped. That can come after a failure was shown, if only
    /// the reply was lost.
    var isLinked: Bool { picked != nil && picked == app.myMemberID }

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
        picked = member.id
        pickingID = member.id
        defer { pickingID = nil }
        do {
            try await app.households.linkMe(to: member.id)
        } catch is CancellationError {
            return
        } catch {
            self.error = ServiceError.from(error).message
            // Not waited for, as on a bad connection it can take as long to fail.
            Task { await app.refresh() }
            return
        }
        await app.refresh()
        // The link was made, but could not be read back. Picking again tries again.
        if !isLinked { error = app.loadError ?? ServiceError.unexpected("not linked").message }
    }

    func notOnList() {
        guard pickingID == nil else { return }
        app.joinedThisSession = false
    }
}
