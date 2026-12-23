import Foundation
import Observation

/// The screens of family setup, in order.
enum SetupStep: Int, CaseIterable { case family, together, lunch, snacks, shop, budget, confirm }

/// "No allergies", or the labels in `Allergen.allCases` order: "Dairy, Nuts".
func allergySummary(_ allergies: Set<Allergen>) -> String {
    guard !allergies.isEmpty else { return "No allergies" }
    return Allergen.allCases.filter(allergies.contains).map(\.label).joined(separator: ", ")
}

/// The answers to family setup, the step it is on, and sending it all once.
@Observable @MainActor
final class SetupModel {
    static let budgetRange = 10...500
    static let snackRange = 0...3

    /// Every change is saved. It can't be changed while it is being sent, or once it has been.
    var draft: SetupDraft {
        get { storedDraft }
        set {
            guard !isLocked else { return }
            let new = Self.withoutChildAsMe(newValue)
            if Self.allergyCheck(new) != Self.allergyCheck(storedDraft) { isTicked = false }
            storedDraft = new
            // Holds allergy data: not after a sign-out has cleared it.
            if !isSignedOut { new.save(to: defaults) }
        }
    }
    private(set) var step = SetupStep.family
    /// Whose details are open on the family step.
    private(set) var openPersonID: DraftPerson.ID?
    /// "I've checked everyone's allergies". It can only be ticked on the screen that shows them.
    var allConfirmed: Bool {
        get { isTicked }
        set {
            if !newValue || step == .confirm { isTicked = newValue }
        }
    }
    private(set) var isSaving = false
    /// The server has a family for this household, and not always this one. Nothing more is sent.
    private(set) var isSaved = false
    private(set) var error: String?
    /// The server had a family before this send, perhaps another adult's, or an earlier one of
    /// these whose reply was lost. What it holds may not be what was on screen.
    private(set) var wasAlreadySetUp = false

    var canContinue: Bool {
        switch step {
        case .family: draft.canLeaveFamilyStep
        case .shop: draft.shop != nil
        case .budget: draft.budget.map(Self.budgetRange.contains) ?? false
        case .confirm: allConfirmed
        case .together, .lunch, .snacks: true
        }
    }

    var continueHint: String? {
        let isSomeoneUnnamed = draft.people.contains {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return step == .family && isSomeoneUnnamed ? "Everyone needs a name." : nil
    }

    private var storedDraft: SetupDraft
    private var isTicked = false

    private let app: AppModel
    private let defaults: UserDefaults
    private let signOutCount: Int
    /// The family this model holds belongs to a session that has ended.
    private var isSignedOut: Bool { app.signOutCount != signOutCount }
    private var isLocked: Bool { isSaving || isSaved }

    init(app: AppModel, defaults: UserDefaults = .standard) {
        self.app = app
        self.defaults = defaults
        signOutCount = app.signOutCount
        if let saved = SetupDraft.load(from: defaults) {
            storedDraft = Self.withoutChildAsMe(saved)
        } else {
            let me = DraftPerson(isMe: true)
            storedDraft = SetupDraft(people: [me])
            openPersonID = me.id
        }
    }

    // MARK: Steps

    func next() {
        guard !isLocked, canContinue, let next = SetupStep(rawValue: step.rawValue + 1) else { return }
        move(to: next)
    }

    func back() {
        guard !isLocked, let previous = SetupStep(rawValue: step.rawValue - 1) else { return }
        move(to: previous)
    }

    private func move(to new: SetupStep) {
        step = new
        openPersonID = nil
        error = nil
        if new == .budget, draft.budget == nil {
            let range = Self.budgetRange
            draft.budget = min(max(draft.suggestedBudget, range.lowerBound), range.upperBound)
        }
    }

    // MARK: People

    func addPerson() {
        guard !isLocked else { return }
        let person = DraftPerson()
        draft.people.append(person)
        openPersonID = person.id
    }

    func removePerson(_ id: DraftPerson.ID) {
        guard !isLocked else { return }
        draft.people.removeAll { $0.id == id }
        if openPersonID == id { openPersonID = nil }
    }

    /// Opens someone's details, going back to the family step for them. Nil closes.
    func openPerson(_ id: DraftPerson.ID?) {
        guard !isLocked else { return }
        if let id {
            guard draft.people.contains(where: { $0.id == id }) else { return }
            if step != .family { move(to: .family) }
        }
        openPersonID = id
    }

    /// Only one person is me, and never a child.
    func setMe(_ isMe: Bool, for id: DraftPerson.ID) {
        guard !isLocked, let index = draft.people.firstIndex(where: { $0.id == id }) else { return }
        guard !isMe || draft.people[index].age == .a else { return }
        var new = draft
        if isMe {
            for other in new.people.indices { new.people[other].isMe = false }
        }
        new.people[index].isMe = isMe
        draft = new
    }

    // MARK: Finishing

    /// Sends the family. True once it has been and the app has moved on. Once the server has it,
    /// calling again only reads the household.
    func finish() async -> Bool {
        guard !isSaving, !isSignedOut, step == .confirm, isSaved || canContinue else { return false }
        error = nil
        isSaving = true
        defer { isSaving = false }

        if !isSaved {
            do {
                try await app.households.finishSetup(draft)
            } catch is CancellationError {
                return false
            } catch {
                guard !isSignedOut else { return false }
                let failure = ServiceError.from(error)
                // Another adult finished first, or the reply to an earlier try was lost.
                guard failure == .alreadySetUp else {
                    self.error = failure.message
                    return false
                }
                wasAlreadySetUp = true
            }
            guard !isSignedOut else { return false }
            isSaved = true
            SetupDraft.clear(from: defaults)
        }

        await app.refresh()
        guard !isSignedOut else { return false }
        guard app.phase == .setup else { return true }
        error = app.loadError ?? ServiceError.unexpected("").message
        return false
    }

    // MARK: Rules

    /// A child marked as me would stop the family step with nothing on screen to say why.
    private static func withoutChildAsMe(_ draft: SetupDraft) -> SetupDraft {
        var draft = draft
        for index in draft.people.indices where draft.people[index].age != .a {
            draft.people[index].isMe = false
        }
        return draft
    }

    /// What the allergy check shows. A change to it takes the tick away.
    private static func allergyCheck(_ draft: SetupDraft) -> [AllergyLine] {
        draft.people.map { AllergyLine(id: $0.id, name: $0.name, allergies: $0.allergies) }
    }

    private struct AllergyLine: Equatable {
        let id: DraftPerson.ID
        let name: String
        let allergies: Set<Allergen>
    }
}
