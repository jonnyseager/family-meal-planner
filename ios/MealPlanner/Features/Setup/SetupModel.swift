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

    /// Every change is saved. It can't be changed while it is being sent, or once it has been, or on the way
    /// back to the start.
    var draft: SetupDraft {
        get { storedDraft }
        set {
            var new = newValue
            // Even back to what was suggested.
            if new.budget != storedDraft.budget { new.isBudgetChanged = true }
            store(new)
        }
    }
    private(set) var step = SetupStep.family {
        didSet { if step != oldValue { moves += 1 } }
    }
    /// Whose details are open on the family step.
    private(set) var openPersonID: DraftPerson.ID? {
        didSet { if openPersonID != oldValue { moves += 1 } }
    }
    /// Goes up whenever they go on, go back, or open or close someone. So a question asked before can tell that
    /// they have moved on, even if they are back where it was asked.
    private(set) var moves = 0
    /// No draft was saved, and Done has not been tapped yet.
    private(set) var isStarting: Bool
    /// "I've checked everyone's allergies". It can only be ticked on the screen that shows them.
    var allConfirmed: Bool {
        get { isTicked }
        set {
            guard !isLocked else { return }
            if !newValue || step == .confirm { isTicked = newValue }
        }
    }
    private(set) var isSaving = false
    /// The server has a family for this household, and not always this one. Nothing more is sent.
    private(set) var isSaved = false
    private(set) var error: String?
    /// On the way back to the start: out of the household, and the answers cleared.
    private(set) var isLeaving = false
    /// Why the last try at that failed, and they are still in setup.
    private(set) var leaveError: String?

    var canContinue: Bool {
        switch step {
        case .family: draft.canLeaveFamilyStep
        case .shop: draft.shop != nil
        case .budget: draft.budget.map(Self.budgetRange.contains) ?? false
        case .confirm: allConfirmed && draft.canLeaveFamilyStep
        case .together, .lunch, .snacks: true
        }
    }

    var continueHint: String? {
        let isSomeoneUnnamed = draft.people.contains(where: \.trimmedName.isEmpty)
        return step == .family && isSomeoneUnnamed ? "Everyone needs a name." : nil
    }

    private var storedDraft: SetupDraft
    private var isTicked = false
    /// Who was me until they were given a child's age. Not stored, so closing the app forgets it.
    private var wasMe: DraftPerson.ID?
    /// The open person was opened from the allergy check, so closing them goes back to it.
    private var returnsToCheck = false

    private let app: AppModel
    private var defaults: UserDefaults { app.defaults }
    private let signOutCount: Int
    /// The one that this family is for.
    private let household: UUID?
    private let patience: Duration
    /// The family this model holds belongs to a session that has ended.
    private var isSignedOut: Bool { app.signOutCount != signOutCount }
    /// The household is still there to be set up, by the adult who began it here.
    private var isStillToDo: Bool { !isSignedOut && app.phase == .setup && app.householdID == household }
    /// Nothing can be changed while the family is being saved, or after, or on the way back to the start.
    var isLocked: Bool { isSaving || isSaved || isLeaving }

    /// `patience` is how long each read of the household is waited for on the way back to the start.
    init(app: AppModel, patience: Duration = .seconds(10)) {
        self.app = app
        self.patience = patience
        signOutCount = app.signOutCount
        household = app.householdID
        if let saved = SetupDraft.load(from: app.defaults) {
            storedDraft = Self.withOneMe(saved)
            isStarting = false
        } else {
            isStarting = true
            let me = DraftPerson(isMe: true)
            storedDraft = SetupDraft(people: [me])
            openPersonID = me.id
        }
    }

    private func store(_ draft: SetupDraft) {
        guard !isLocked else { return }
        let new = withMeBack(Self.withOneMe(draft, before: storedDraft))
        if Self.allergyCheck(new) != Self.allergyCheck(storedDraft) { isTicked = false }
        storedDraft = new
        // Holds allergy data: not once a sign-out, leaving, or the end of setup has cleared it.
        if isStillToDo { new.save(to: defaults) }
    }

    /// Someone who stopped being me only because of a child's age is me again with an adult's,
    /// unless somebody else has been chosen since.
    private func withMeBack(_ draft: SetupDraft) -> SetupDraft {
        if draft.people.contains(where: \.isMe) {
            wasMe = nil
            return draft
        }
        // Turned off by hand, they are still an adult.
        if let me = storedDraft.people.first(where: \.isMe)?.id,
           draft.people.contains(where: { $0.id == me && $0.age != .a }) {
            wasMe = me
        }
        guard let index = draft.people.firstIndex(where: { $0.id == wasMe && $0.age == .a }) else { return draft }
        wasMe = nil
        var draft = draft
        draft.people[index].isMe = true
        return draft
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
        returnsToCheck = false
        error = nil
        if new == .budget { suggestBudget() }
    }

    /// Only on arriving at the budget, so that it never changes unseen.
    private func suggestBudget() {
        guard draft.budget == nil || draft.isBudgetChanged == false else { return }
        var new = draft
        new.budget = suggestedBudget
        new.isBudgetChanged = false
        store(new)
    }

    /// What families like this one often spend, and where the budget starts.
    var suggestedBudget: Int {
        min(max(draft.suggestedBudget, Self.budgetRange.lowerBound), Self.budgetRange.upperBound)
    }

    // MARK: People

    func addPerson() {
        guard !isLocked else { return }
        let person = DraftPerson()
        draft.people.append(person)
        openPersonID = person.id
    }

    /// The last person stays.
    func canRemove(_ id: DraftPerson.ID) -> Bool {
        draft.people.count > 1 && person(id) != nil
    }

    /// Someone with nothing to lose goes without being asked about.
    func removalNeedsAsking(_ id: DraftPerson.ID) -> Bool {
        guard let person = person(id) else { return false }
        return !person.trimmedName.isEmpty || !person.allergies.isEmpty
    }

    func removePerson(_ id: DraftPerson.ID) {
        guard !isLocked, canRemove(id) else { return }
        draft.people.removeAll { $0.id == id }
        if openPersonID == id { leavePerson() }
    }

    /// Opens someone's details, going back to the family step for them.
    func openPerson(_ id: DraftPerson.ID) {
        guard !isLocked, person(id) != nil else { return }
        if step != .family {
            let isFromCheck = step == .confirm
            move(to: .family)
            returnsToCheck = isFromCheck
        }
        openPersonID = id
    }

    /// The open person has a name that is not only spaces.
    var canClosePerson: Bool {
        openPersonID.flatMap(person)?.trimmedName.isEmpty == false
    }

    /// "Done".
    func closePerson() {
        guard !isLocked, canClosePerson else { return }
        isStarting = false
        leavePerson()
    }

    private func leavePerson() {
        openPersonID = nil
        if returnsToCheck { move(to: .confirm) }
    }

    func person(_ id: DraftPerson.ID) -> DraftPerson? {
        draft.people.first { $0.id == id }
    }

    /// Changes one person's answers, and nobody else's. Nothing once they have gone.
    func edit(_ id: DraftPerson.ID, _ change: (inout DraftPerson) -> Void) {
        guard !isLocked, let index = draft.people.firstIndex(where: { $0.id == id }) else { return }
        change(&draft.people[index])
    }

    /// Makes a change that was chosen in someone's details, unless they have been closed. A finger resting
    /// on one of their chips can lift just after another has tapped "Done".
    func whileOpen(_ id: DraftPerson.ID, _ change: () -> Void) {
        if openPersonID == id { change() }
    }

    /// Only one person is me, and never a child.
    func setMe(_ isMe: Bool, for id: DraftPerson.ID) {
        guard !isLocked, let index = draft.people.firstIndex(where: { $0.id == id }) else { return }
        guard !isMe || draft.people[index].age == .a else { return }
        draft.people[index].isMe = isMe
    }

    // MARK: Going back to the start

    /// The first step has a way back too, to where a household is started or joined. So does the first screen
    /// of all. It is not on anyone's details opened later, where "Done" is the way out.
    var canLeave: Bool {
        !isLocked && step == .family && (openPersonID == nil || isStarting)
    }

    /// Takes them out of the household and clears the answers. It goes by whether they are still in setup and
    /// not by what came back, as the reply can be lost. If they are, nothing has been cleared.
    func leaveSetup() async {
        // Before anything else, or a try that sends nothing would leave the last one's reason.
        leaveError = nil
        guard canLeave, isStillToDo else { return }
        isLeaving = true
        defer { isLeaving = false }
        // A leave that was already out can end well, and have been about the household before this one.
        var why = ServiceError.unexpected("still in setup")
        do {
            try await app.leaveSetup(patience: patience)
        } catch {
            why = ServiceError.from(error)
        }
        if isStillToDo { leaveError = why.message }
    }

    // MARK: Finishing

    /// "Plan my week" can be tapped. Once saved it only reads the household, whatever is on screen.
    var canFinish: Bool { !isSaving && step == .confirm && (isSaved || canContinue) }

    /// The app has something to say about how setup ended: not every answer given here was kept.
    var hasNotice: Bool { app.setupNotice != nil }

    /// Sends the family. True once it has been and the app has moved on. Once the server has it,
    /// calling again only reads the household.
    func finish() async -> Bool {
        guard canFinish, !isSignedOut else { return false }
        error = nil
        isSaving = true
        defer { isSaving = false }

        if !isSaved {
            do {
                try await app.households.finishSetup(draft)
                guard !isSignedOut else { return false }
                app.setupWasSaved()
            } catch is CancellationError {
                return false
            } catch {
                guard !isSignedOut else { return false }
                let failure = ServiceError.from(error)
                // Another adult finished first, or the reply to an earlier try was lost.
                guard failure == .alreadySetUp else {
                    switch failure {
                    case .notSignedIn, .unexpected:
                        // The session or the household may have gone. Reading it moves the app to
                        // the right screen, or every try would end in this same message.
                        await app.refresh()
                        guard !isSignedOut, app.phase == .setup else { return false }
                    default:
                        break
                    }
                    self.error = failure.message
                    return false
                }
                // What it holds may not be what was on screen, so the draft stays: `AppModel`
                // says so as it throws it away, even if that is at the next launch.
            }
            isSaved = true
        }

        await app.refresh()
        guard !isSignedOut else { return false }
        guard app.phase == .setup else { return true }
        error = app.loadError ?? ServiceError.unexpected("").message
        return false
    }

    // MARK: Rules

    /// A child marked as me, or a second person, would stop the family step with nothing on screen
    /// to say why. Of two, whoever was not me before is.
    private static func withOneMe(_ draft: SetupDraft, before: SetupDraft? = nil) -> SetupDraft {
        let marked = draft.people.filter { $0.isMe && $0.age == .a }.map(\.id)
        let before = before?.people.filter(\.isMe).map(\.id) ?? []
        let me = marked.first { !before.contains($0) } ?? marked.first
        var draft = draft
        for index in draft.people.indices {
            draft.people[index].isMe = draft.people[index].id == me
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
