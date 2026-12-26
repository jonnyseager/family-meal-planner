import Foundation
import os
import Testing
@testable import MealPlanner

// The time limit is there so that a broken guard fails a test instead of hanging the run.
@Suite(.timeLimit(.minutes(1)))
@MainActor
final class SetupModelTests {
    private let auth = FakeSessions()
    private let households = FakeHouseholds()
    private let suite = "SetupModelTests-\(UUID())"
    private let defaults: UserDefaults
    private let app: AppModel

    init() {
        defaults = UserDefaults(suiteName: suite)!
        app = AppModel(auth: auth, households: households, defaults: defaults)
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    /// Waits for what another task does. Bounded, so a model that never does it fails the test.
    private func eventually(_ condition: () async -> Bool) async {
        for _ in 0..<2000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out")
    }

    /// A model for a signed-in adult whose household has nobody in it yet.
    private func model(patience: Duration = .seconds(10)) async -> SetupModel {
        await households.set(household: summary(memberCount: 0))
        let app = app
        Task { await app.start() }
        auth.send(true)
        await eventually { app.phase == .setup }
        return SetupModel(app: app, patience: patience)
    }

    /// Answers every question from wherever the model is, and stops on `step`.
    private func walk(_ model: SetupModel, to step: SetupStep) {
        for index in model.draft.people.indices where model.draft.people[index].name.isEmpty {
            model.draft.people[index].name = "Sam"
        }
        model.draft.shop = model.draft.shop ?? "Tesco"
        for _ in SetupStep.allCases where model.step.rawValue < step.rawValue { model.next() }
        #expect(model.step == step)
    }

    /// On the last screen, ticked.
    private func readyToFinish() async -> SetupModel {
        let model = await model()
        walk(model, to: .confirm)
        model.allConfirmed = true
        return model
    }

    /// The server now has the family.
    private func serverHasTheFamily() async {
        await households.set(household: summary(memberCount: 1))
    }

    private var saved: SetupDraft? { SetupDraft.load(from: defaults) }

    private func signOut() async {
        auth.send(false)
        await eventually { app.phase == .signedOut }
    }

    // MARK: 1. Start

    @Test func aNewModelStartsOnFamilyWithMeOpen() async throws {
        let model = await model()
        #expect(model.step == .family)
        #expect(model.draft.people.count == 1)
        let me = try #require(model.draft.people.first)
        #expect(me.age == .a)
        #expect(me.isMe)
        #expect(me.name.isEmpty)
        #expect(model.openPersonID == me.id)
        #expect(!model.allConfirmed)
        #expect(!model.isSaving)
        #expect(!model.isSaved)
        #expect(model.error == nil)
    }

    @Test func aSavedDraftIsReopenedOnFamilyWithNothingTickedOrOpen() async {
        let first = await readyToFinish()
        first.draft.people[0].allergies = [.nuts]
        first.allConfirmed = true
        let second = SetupModel(app: app)
        #expect(second.draft == first.draft)
        #expect(second.step == .family)
        #expect(!second.allConfirmed)
        #expect(second.openPersonID == nil)
    }

    @Test func aSavedChildMarkedAsMeLosesTheMark() async {
        var draft = SetupDraft()
        draft.people = [DraftPerson(name: "Ana", age: .c, isMe: true)]
        draft.save(to: defaults)
        let model = await model()
        #expect(!model.draft.people[0].isMe)
        #expect(model.canContinue)
    }

    // MARK: 2. Continuing

    @Test func familyNeedsEveryoneNamed() async {
        let model = await model()
        #expect(!model.canContinue)
        #expect(model.continueHint == "Everyone needs a name.")
        model.draft.people[0].name = " \n "
        #expect(!model.canContinue)
        #expect(model.continueHint == "Everyone needs a name.")
        model.draft.people[0].name = "Sam"
        #expect(model.canContinue)
        #expect(model.continueHint == nil)
    }

    @Test func aFamilyWithNobodyCannotGoOnAndGivesNoHint() async {
        let model = await model()
        model.draft.people = []
        #expect(!model.canContinue)
        #expect(model.continueHint == nil)
    }

    @Test func theShopAndBudgetStepsNeedAnAnswer() async {
        let model = await model()
        model.draft.people[0].name = "Sam"
        model.next()
        #expect(model.canContinue)
        model.next()
        #expect(model.canContinue)
        model.next()
        #expect(model.canContinue)
        model.next()
        #expect(model.step == .shop)
        #expect(!model.canContinue)
        #expect(model.continueHint == nil)
        model.next()
        #expect(model.step == .shop)
        model.draft.shop = "Aldi"
        model.next()
        #expect(model.step == .budget)
        for (budget, allowed) in [(9, false), (10, true), (500, true), (501, false)] {
            model.draft.budget = budget
            #expect(model.canContinue == allowed, "budget \(budget)")
        }
        model.draft.budget = nil
        #expect(!model.canContinue)
    }

    @Test func theHintIsOnlyForTheFamilyStep() async {
        let model = await model()
        walk(model, to: .together)
        model.draft.people[0].name = ""
        #expect(model.continueHint == nil)
    }

    // MARK: 3. Next and back

    @Test func nextWithABlankNameDoesNothing() async {
        let model = await model()
        let open = model.openPersonID
        model.next()
        #expect(model.step == .family)
        #expect(model.openPersonID == open)
    }

    @Test func theStepsGoInOrderAndStopAtEitherEnd() async {
        let model = await model()
        model.back()
        #expect(model.step == .family)
        model.draft.people[0].name = "Sam"
        model.draft.shop = "Lidl"
        var seen = [model.step]
        for _ in 0..<6 {
            model.next()
            seen.append(model.step)
        }
        #expect(seen == SetupStep.allCases)
        model.allConfirmed = true
        model.next()
        #expect(model.step == .confirm)
        model.back()
        #expect(model.step == .budget)
    }

    @Test func movingClosesTheOpenPerson() async {
        let model = await model()
        model.draft.people[0].name = "Sam"
        #expect(model.openPersonID != nil)
        model.next()
        #expect(model.openPersonID == nil)
        model.back()
        #expect(model.openPersonID == nil)
    }

    @Test func movingClearsTheError() async {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.offline)
        #expect(await model.finish() == false)
        #expect(model.error != nil)
        model.back()
        #expect(model.error == nil)
    }

    // MARK: 4. Budget

    @Test func theBudgetStartsAtTheSuggestion() async {
        let model = await model()
        model.addPerson()
        model.draft.people[1].age = .t
        model.draft.people[1].name = "Bo"
        walk(model, to: .shop)
        #expect(model.draft.budget == nil)
        model.next()
        #expect(model.draft.budget == 30)
        #expect(saved?.budget == 30)
    }

    @Test func aHugeSuggestionIsHeldInsideTheRange() async {
        let model = await model()
        for _ in 0..<30 { model.addPerson() }
        walk(model, to: .budget)
        #expect(model.draft.budget == 500)
        // What the screen says families like this one spend.
        #expect(model.suggestedBudget == 500)
    }

    @Test func aBudgetAlreadyThereIsKept() async {
        let model = await model()
        walk(model, to: .budget)
        model.draft.budget = 75
        model.back()
        model.next()
        #expect(model.draft.budget == 75)
        model.next()
        model.back()
        #expect(model.draft.budget == 75)
    }

    /// Back to the family step for two more adults, and on to the budget again.
    private func addTwoAdults(_ model: SetupModel) {
        for _ in SetupStep.allCases { model.back() }
        for _ in 0..<2 { model.addPerson() }
        walk(model, to: .budget)
    }

    @Test func aBudgetNobodyChangedFollowsTheFamily() async {
        let model = await model()
        walk(model, to: .budget)
        #expect(model.draft.budget == 25)
        addTwoAdults(model)
        #expect(model.draft.budget == 60)
        // What the sentence under it says.
        #expect(model.suggestedBudget == 60)
        #expect(saved?.budget == 60)
    }

    @Test func aBudgetTheParentChangedIsKept() async {
        let model = await model()
        walk(model, to: .budget)
        model.draft.budget = 30
        addTwoAdults(model)
        #expect(model.draft.budget == 30)
    }

    @Test func aBudgetChangedBackToTheOldSuggestionIsKept() async {
        let model = await model()
        walk(model, to: .budget)
        model.draft.budget = 30
        model.draft.budget = 25
        addTwoAdults(model)
        #expect(model.draft.budget == 25)
    }

    @Test(arguments: [(nil, 60), (30, 30), (25, 25)] as [(Int?, Int)])
    func whetherTheBudgetWasChangedOutlastsTheApp(changedTo: Int?, budget: Int) async {
        let first = await model()
        walk(first, to: .budget)
        if let changedTo {
            first.draft.budget = 30
            first.draft.budget = changedTo
        }
        let second = SetupModel(app: app)
        #expect(second.draft == first.draft)
        addTwoAdults(second)
        #expect(second.draft.budget == budget)
    }

    /// Nobody knows whether it was changed.
    @Test func aBudgetInADraftFromAnOlderVersionIsKept() async {
        SetupDraft(people: [DraftPerson(name: "Sam")], budget: 75).save(to: defaults)
        let model = await model()
        walk(model, to: .budget)
        #expect(model.draft.budget == 75)
    }

    /// What is sent is the figure they last saw.
    @Test func changingSomeoneFromTheCheckLeavesTheBudgetUntilItIsSeenAgain() async throws {
        let model = await model()
        model.addPerson()
        walk(model, to: .confirm)
        #expect(model.draft.budget == 40)
        let second = model.draft.people[1].id
        model.openPerson(second)
        model.edit(second) { $0.age = .t }
        model.closePerson()
        #expect(model.step == .confirm)
        #expect(model.suggestedBudget == 30)
        #expect(model.draft.budget == 40)
        model.back()
        #expect(model.draft.budget == 30)
        model.next()
        model.openPerson(second)
        model.edit(second) { $0.age = .a }
        model.closePerson()
        model.allConfirmed = true
        await serverHasTheFamily()
        #expect(await model.finish())
        #expect(try #require(await households.sent.first).budget == 30)
    }

    // MARK: 5. The tick

    @Test func confirmingNeedsTheTick() async {
        let model = await model()
        walk(model, to: .confirm)
        #expect(!model.canContinue)
        model.allConfirmed = true
        #expect(model.allConfirmed)
        #expect(model.canContinue)
        model.allConfirmed = false
        #expect(!model.canContinue)
    }

    @Test(arguments: [SetupStep.family, .together, .lunch, .snacks, .shop, .budget])
    func theTickCannotBeSetBeforeTheLastScreen(step: SetupStep) async {
        let model = await model()
        walk(model, to: step)
        model.allConfirmed = true
        #expect(!model.allConfirmed)
    }

    // A tick already given is not undone by the box being set again from elsewhere.
    @Test func settingTheTickFromAnotherScreenChangesNothing() async {
        let model = await readyToFinish()
        model.back()
        model.allConfirmed = true
        #expect(model.allConfirmed)
        model.next()
        #expect(model.canContinue)
    }

    enum Change: CaseIterable {
        case allergyAdded, allergyRemoved, renamed, namesSwapped, allergiesSwapped, added, removed,
             addedToTheDraft, removedFromTheDraft
    }

    @Test(arguments: Change.allCases)
    func aChangeToWhoHasWhichAllergyTakesTheTickAway(change: Change) async {
        let model = await model()
        model.addPerson()
        model.draft.people[0].name = "Sam"
        model.draft.people[1].name = "Bo"
        model.draft.people[1].allergies = [.nuts]
        walk(model, to: .confirm)
        model.allConfirmed = true
        switch change {
        case .allergyAdded: model.draft.people[0].allergies.insert(.egg)
        case .allergyRemoved: model.draft.people[1].allergies = []
        case .renamed: model.draft.people[1].name = "Bob"
        case .namesSwapped:
            var draft = model.draft
            draft.people[0].name = "Bo"
            draft.people[1].name = "Sam"
            model.draft = draft
        case .allergiesSwapped:
            var draft = model.draft
            draft.people[0].allergies = [.nuts]
            draft.people[1].allergies = []
            model.draft = draft
        case .added: model.addPerson()
        case .removed: model.removePerson(model.draft.people[1].id)
        case .addedToTheDraft: model.draft.people.append(DraftPerson(name: "Cy"))
        case .removedFromTheDraft: model.draft.people.removeLast()
        }
        #expect(!model.allConfirmed)
        #expect(!model.canContinue)
    }

    @Test func otherChangesLeaveTheTick() async {
        let model = await readyToFinish()
        model.draft.budget = 80
        model.draft.shop = "Asda"
        model.draft.together.lunch = true
        model.draft.people[0].age = .o
        model.draft.people[0].vegetarian = true
        model.draft.people[0].dislikes = "Olives"
        model.draft.people[0].lunchAway = true
        model.draft.people[0].snacks = 3
        // The same values again are not a change.
        model.draft.people[0].name = "Sam"
        model.draft.people[0].allergies = []
        #expect(model.allConfirmed)
    }

    // MARK: The check

    /// Name and allergies, as each row has them.
    private func shown(_ model: SetupModel) -> [String] {
        AllergyCheckStep(model: model).rows.map { "\($0.name): \($0.allergies)" }
    }

    /// Name and allergies, as the server is sent them.
    private func toBeSent(_ draft: SetupDraft) -> [String] {
        draft.memberRows().map { row in
            "\(row.name): \(row.allergies.isEmpty ? "No allergies" : row.allergies.map(\.label).joined(separator: ", "))"
        }
    }

    @Test func everyAllergenOnePersonHasIsInTheirRow() async throws {
        let model = await model()
        model.addPerson()
        walk(model, to: .confirm)
        let id = model.draft.people[1].id
        for allergen in Allergen.allCases {
            model.edit(id) { $0.allergies.insert(allergen) }
            // At that moment, and nobody else's.
            #expect(try #require(AllergyCheckStep(model: model).rows.last).allergies.contains(allergen.label))
            #expect(shown(model) == toBeSent(model.draft))
        }
        #expect(shown(model) == ["Sam: No allergies", "Sam: Gluten, Dairy, Egg, Fish, Nuts, Sesame, Soy"])
        for allergen in Allergen.allCases {
            model.edit(id) { $0.allergies.remove(allergen) }
            #expect(try #require(AllergyCheckStep(model: model).rows.last).allergies.contains(allergen.label) == false)
            #expect(shown(model) == toBeSent(model.draft))
        }
    }

    @Test func removingSomeoneTakesTheirRowAway() async {
        let model = await model()
        for _ in 0..<2 { model.addPerson() }
        for (index, name) in ["Sam", "Leo", "Mia"].enumerated() { model.draft.people[index].name = name }
        model.draft.people[1].allergies = [.nuts]
        model.draft.people[2].allergies = [.dairy, .egg]
        walk(model, to: .confirm)
        #expect(shown(model) == ["Sam: No allergies", "Leo: Nuts", "Mia: Dairy, Egg"])
        let leo = model.draft.people[1].id
        model.openPerson(leo)
        model.removePerson(leo)
        #expect(model.step == .confirm)
        #expect(shown(model) == ["Sam: No allergies", "Mia: Dairy, Egg"])
        #expect(!AllergyCheckStep(model: model).rows.map(\.id).contains(leo))
        #expect(shown(model) == toBeSent(model.draft))
    }

    @Test func twoPeopleWithOneNameKeepTheirOwnAllergies() async throws {
        let model = await model()
        model.addPerson()
        walk(model, to: .confirm)
        let (first, second) = (model.draft.people[0].id, model.draft.people[1].id)
        #expect(model.draft.people.map(\.name) == ["Sam", "Sam"])
        model.edit(second) { $0.allergies = [.nuts] }
        #expect(shown(model) == ["Sam: No allergies", "Sam: Nuts"])
        model.edit(first) { $0.allergies = [.egg] }
        #expect(shown(model) == ["Sam: Egg", "Sam: Nuts"])
        #expect(AllergyCheckStep(model: model).rows.map(\.id) == [first, second])
        model.allConfirmed = true
        await serverHasTheFamily()
        let onScreen = shown(model)
        #expect(await model.finish())
        #expect(onScreen == toBeSent(try #require(await households.sent.first)))
    }

    /// Spaces round a name are neither shown nor sent.
    @Test func theCheckHasNamesAsTheyAreSent() async {
        let model = await model()
        walk(model, to: .confirm)
        model.draft.people[0].name = " Sam \n"
        #expect(shown(model) == ["Sam: No allergies"])
        #expect(shown(model) == toBeSent(model.draft))
    }

    @Test func theCheckIsReadOutInFull() {
        #expect(allergyDescription(DraftPerson(name: "Leo", age: .y, allergies: [.nuts])) == "Leo, allergies: nuts")
        #expect(allergyDescription(DraftPerson(name: "Sam", isMe: true)) == "Sam, no allergies")
        #expect(
            allergyDescription(DraftPerson(name: "Noah", allergies: Set(Allergen.allCases)))
                == "Noah, allergies: gluten, dairy, egg, fish, nuts, sesame, soy"
        )
    }

    // MARK: Summary

    @Test func theAllergySummaryNamesThemInOrder() {
        #expect(allergySummary([]) == "No allergies")
        #expect(allergySummary([.nuts, .dairy]) == "Dairy, Nuts")
        #expect(allergySummary(Set(Allergen.allCases)) == "Gluten, Dairy, Egg, Fish, Nuts, Sesame, Soy")
    }

    // MARK: 6. People

    @Test func anAddedPersonIsABlankAdultWhoIsOpen() async throws {
        let model = await model()
        model.addPerson()
        #expect(model.draft.people.count == 2)
        let added = try #require(model.draft.people.last)
        #expect(added == DraftPerson(id: added.id))
        #expect(!added.isMe)
        #expect(model.openPersonID == added.id)
    }

    @Test func removingTheOpenPersonClosesThem() async {
        let model = await model()
        let first = model.draft.people[0].id
        model.addPerson()
        let second = model.draft.people[1].id
        model.removePerson(first)
        #expect(model.openPersonID == second)
        model.addPerson()
        let third = model.draft.people[1].id
        model.removePerson(third)
        #expect(model.openPersonID == nil)
        #expect(model.draft.people.map(\.id) == [second])
    }

    @Test func openingSomeoneGoesBackToThemOnTheFamilyStep() async {
        let model = await readyToFinish()
        let id = model.draft.people[0].id
        await households.fail(action: ServiceError.offline)
        _ = await model.finish()
        model.openPerson(id)
        #expect(model.step == .family)
        #expect(model.openPersonID == id)
        #expect(model.error == nil)
        model.closePerson()
        #expect(model.openPersonID == nil)
        #expect(model.step == .confirm)
    }

    @Test func openingNobodyKnownDoesNothing() async {
        let model = await readyToFinish()
        model.openPerson(UUID())
        #expect(model.step == .confirm)
        #expect(model.openPersonID == nil)
    }

    @Test func onlyOneAdultIsMe() async {
        let model = await model()
        model.addPerson()
        let (first, second) = (model.draft.people[0].id, model.draft.people[1].id)
        model.setMe(true, for: second)
        #expect(model.draft.people.map(\.isMe) == [false, true])
        model.setMe(false, for: first)
        #expect(model.draft.people.map(\.isMe) == [false, true])
        model.setMe(false, for: second)
        #expect(model.draft.people.map(\.isMe) == [false, false])
    }

    @Test func aChildCannotBeMe() async {
        let model = await model()
        model.addPerson()
        model.draft.people[1].age = .y
        model.setMe(true, for: model.draft.people[1].id)
        #expect(model.draft.people.map(\.isMe) == [true, false])
        model.setMe(true, for: UUID())
        #expect(model.draft.people.map(\.isMe) == [true, false])
    }

    @Test func becomingAChildOrBeingMarkedClearsTheMark() async {
        let model = await model()
        model.draft.people[0].name = "Sam"
        model.draft.people[0].age = .c
        #expect(!model.draft.people[0].isMe)
        #expect(model.canContinue)
        model.draft.people[0].isMe = true
        #expect(!model.draft.people[0].isMe)
        model.draft.people.append(DraftPerson(name: "Bo", age: .t, isMe: true))
        #expect(!model.draft.people[1].isMe)
        #expect(saved?.people.contains(where: \.isMe) == false)
    }

    /// A child's age tapped by mistake, and put right.
    @Test func meComesBackWithAnAdultAge() async {
        let model = await model()
        let me = model.draft.people[0].id
        model.edit(me) { $0.age = .c }
        #expect(model.person(me)?.isMe == false)
        // By way of another child's age.
        model.edit(me) { $0.age = .t }
        #expect(model.person(me)?.isMe == false)
        // Who was me is not stored.
        #expect(saved?.people.contains(where: \.isMe) == false)
        model.edit(me) { $0.age = .a }
        #expect(model.person(me)?.isMe == true)
        #expect(saved == model.draft)
    }

    @Test func meStaysOffWhenTurnedOffByHand() async {
        let model = await model()
        let me = model.draft.people[0].id
        // Once it has come back by itself, turning it off still counts.
        model.edit(me) { $0.age = .c }
        model.edit(me) { $0.age = .a }
        #expect(model.person(me)?.isMe == true)
        model.setMe(false, for: me)
        model.edit(me) { $0.age = .c }
        model.edit(me) { $0.age = .a }
        #expect(model.person(me)?.isMe == false)
    }

    @Test func meStaysWithWhoeverWasChosenSince() async {
        let model = await model()
        model.addPerson()
        let (first, second) = (model.draft.people[0].id, model.draft.people[1].id)
        model.edit(first) { $0.age = .c }
        model.setMe(true, for: second)
        model.edit(first) { $0.age = .a }
        #expect(model.draft.people.map(\.isMe) == [false, true])
        // Nor once they are not me either.
        model.edit(first) { $0.age = .c }
        model.setMe(false, for: second)
        model.edit(first) { $0.age = .a }
        #expect(model.draft.people.map(\.isMe) == [false, false])
    }

    /// Two would stop the family step with nothing on screen to say why.
    @Test func onlyOnePersonIsMeHoweverTheyAreMarked() async {
        SetupDraft(people: [DraftPerson(name: "Sam", isMe: true), DraftPerson(name: "Alex", isMe: true)])
            .save(to: defaults)
        let model = await model()
        #expect(model.draft.people.map(\.isMe) == [true, false])
        // Whoever was marked last is me.
        model.draft.people[1].isMe = true
        #expect(model.draft.people.map(\.isMe) == [false, true])
        #expect(saved == model.draft)
        model.edit(model.draft.people[0].id) { $0.isMe = true }
        #expect(model.draft.people.map(\.isMe) == [true, false])
        #expect(model.canContinue)
    }

    @Test func editingSomeoneChangesThemAndNobodyElse() async {
        let model = await model()
        model.addPerson()
        let (first, second) = (model.draft.people[0], model.draft.people[1])
        model.edit(second.id) {
            $0.name = "Leo"
            $0.allergies.insert(.nuts)
        }
        #expect(model.draft.people == [first, DraftPerson(id: second.id, name: "Leo", allergies: [.nuts])])
        #expect(saved == model.draft)
        #expect(model.person(second.id)?.allergies == [.nuts])
        // Two ticks before the screen has caught up are both kept.
        model.edit(second.id) { $0.allergies.insert(.egg) }
        model.edit(second.id) { $0.allergies.insert(.soy) }
        #expect(model.person(second.id)?.allergies == [.nuts, .egg, .soy])
    }

    // Such as a field that gives back what was typed as its screen goes.
    @Test func editingSomeoneWhoHasGoneChangesNothing() async {
        let model = await model()
        model.addPerson()
        let gone = model.draft.people[0].id
        model.removePerson(gone)
        let before = model.draft
        model.edit(gone) { $0.allergies = [.fish] }
        #expect(model.draft == before)
        #expect(model.person(gone) == nil)
    }

    /// A finger resting on one of their chips can lift just after another has tapped "Done".
    @Test func whatIsChosenInSomeonesDetailsCountsOnlyWhileTheyAreOpen() async {
        let model = await model()
        walk(model, to: .confirm)
        let me = model.draft.people[0].id
        func choose() {
            model.whileOpen(me) { model.edit(me) { $0.allergies.insert(.nuts) } }
            model.whileOpen(me) { model.setMe(false, for: me) }
        }
        model.allConfirmed = true
        let before = model.draft

        model.openPerson(me)
        model.closePerson()
        choose()
        #expect(model.draft == before, "Changed once closed")
        #expect(model.allConfirmed)

        model.openPerson(me)
        model.addPerson()
        let withSomeoneElseOpen = model.draft
        choose()
        #expect(model.draft == withSomeoneElseOpen, "Changed from someone else's details")

        model.openPerson(me)
        choose()
        #expect(model.person(me)?.allergies == [.nuts])
        #expect(model.person(me)?.isMe == false)
    }

    @Test func aChildWhoWasMeIsNotMeOnceEdited() async {
        let model = await model()
        let me = model.draft.people[0].id
        #expect(model.person(me)?.isMe == true)
        // The age already chosen, again.
        model.edit(me) { $0.age = .a }
        #expect(model.person(me)?.isMe == true)
        model.edit(me) { $0.age = .c }
        #expect(model.person(me)?.isMe == false)
    }

    // MARK: 7. Saving the draft

    @Test func everyChangeIsSaved() async {
        let model = await model()
        model.draft.people[0].name = "Sam"
        #expect(saved == model.draft)
        model.draft.people[0].allergies = [.sesame]
        #expect(saved?.people[0].allergies == [.sesame])
        model.addPerson()
        #expect(saved == model.draft)
        model.removePerson(model.draft.people[1].id)
        #expect(saved == model.draft)
        model.setMe(false, for: model.draft.people[0].id)
        #expect(saved == model.draft)
        model.draft.together.breakfast = true
        #expect(saved == model.draft)
    }

    /// The app closed after them, and opened again.
    @Test func theFiveMiddleAnswersOutlastTheApp() async {
        let first = await model()
        first.addPerson()
        walk(first, to: .together)
        first.draft.together = Together(breakfast: true, lunch: true, dinner: false)
        first.next()
        first.edit(first.draft.people[1].id) { $0.lunchAway = true }
        first.next()
        first.edit(first.draft.people[0].id) { $0.snacks = 3 }
        first.edit(first.draft.people[1].id) { $0.snacks = 0 }
        first.next()
        first.draft.shop = "Aldi"
        first.next()
        first.draft.budget = 95
        #expect(first.step == .budget)

        let second = SetupModel(app: app)
        #expect(second.draft.together == Together(breakfast: true, lunch: true, dinner: false))
        #expect(second.draft.people.map(\.lunchAway) == [false, true])
        #expect(second.draft.people.map(\.snacks) == [3, 0])
        #expect(second.draft.shop == "Aldi")
        #expect(second.draft.budget == 95)
        // And they are still there on the way through.
        walk(second, to: .confirm)
        #expect(second.draft == first.draft)
    }

    @Test func nothingIsWrittenAfterASignOut() async {
        let model = await model()
        model.draft.people[0].allergies = [.nuts]
        #expect(saved != nil)
        await signOut()
        #expect(saved == nil)
        model.draft.people[0].name = "Sam"
        model.draft.people[0].allergies = [.egg]
        model.addPerson()
        #expect(saved == nil)
    }

    @Test func signingBackInDoesNotLetAnOldModelWriteOrSend() async {
        let model = await readyToFinish()
        await signOut()
        auth.send(true)
        await eventually { app.phase == .setup }
        model.draft.people[0].name = "Old"
        #expect(saved == nil)
        #expect(await model.finish() == false)
        #expect(await households.sent.isEmpty)
    }

    @Test func nothingIsWrittenOnceSaved() async {
        let model = await readyToFinish()
        model.draft.people[0].allergies = [.nuts]
        model.allConfirmed = true
        await serverHasTheFamily()
        #expect(await model.finish())
        model.draft.people[0].name = "Alex"
        #expect(saved == nil)
    }

    // MARK: 8. Finishing

    @Test func finishingSendsWhatIsOnScreen() async throws {
        let model = await model()
        model.draft.people[0].name = "Sam"
        model.draft.people[0].allergies = [.nuts, .dairy]
        model.addPerson()
        model.draft.people[1].name = "Bo"
        model.draft.people[1].age = .c
        model.draft.people[1].allergies = [.egg]
        model.addPerson()
        model.draft.people[2].name = "Alex"
        model.setMe(true, for: model.draft.people[2].id)
        walk(model, to: .confirm)
        model.allConfirmed = true
        let shown = model.draft
        await serverHasTheFamily()
        #expect(await model.finish())
        let sent = try #require(await households.sent.first)
        #expect(sent.memberRows() == shown.memberRows())
        #expect(sent.memberRows().map(\.name) == ["Sam", "Bo", "Alex"])
        #expect(sent.memberRows().map(\.allergies) == [[.dairy, .nuts], [.egg], []])
        #expect(sent.meIndex == 2)
        #expect(sent == shown)
        #expect(model.isSaved)
        #expect(!model.hasNotice)
        #expect(app.setupNotice == nil)
        #expect(!model.isSaving)
        #expect(model.error == nil)
        #expect(saved == nil)
        #expect(app.phase == .ready)
    }

    @Test func finishingNeedsTheLastScreenAndTheTick() async {
        let model = await model()
        walk(model, to: .budget)
        #expect(await model.finish() == false)
        model.next()
        #expect(await model.finish() == false)
        model.allConfirmed = true
        model.draft.people[0].allergies = [.fish]
        #expect(await model.finish() == false)
        #expect(await households.sent.isEmpty)
        #expect(!model.isSaved)
        #expect(saved == model.draft)
    }

    @Test func aFamilyAlreadySetUpCountsAsDone() async {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.alreadySetUp)
        await serverHasTheFamily()
        #expect(await model.finish())
        #expect(model.isSaved)
        #expect(app.setupNotice == .alreadySetUp)
        #expect(model.hasNotice, "The phone would give its tap for a success")
        #expect(model.error == nil)
        #expect(saved == nil)
        #expect(app.phase == .ready)
    }

    @Test func aLostReplyIsPutRightByTryingAgain() async {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.offline)
        #expect(await model.finish() == false)
        #expect(model.error == ServiceError.offline.message)
        #expect(!model.isSaved)
        #expect(!model.isSaving)
        #expect(saved == model.draft)
        #expect(app.phase == .setup)
        // The server had taken it after all.
        await households.fail(action: ServiceError.alreadySetUp)
        await serverHasTheFamily()
        #expect(await model.finish())
        #expect(app.setupNotice == .alreadySetUp)
        #expect(model.error == nil)
        #expect(saved == nil)
    }

    // The server may hold the version from before the allergy was added.
    @Test func anAllergyAddedAfterALostReplyIsNotPassedOffAsSaved() async throws {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.offline)
        #expect(await model.finish() == false)
        #expect(app.setupNotice == nil)
        model.draft.people[0].allergies = [.nuts]
        model.allConfirmed = true
        await households.fail(action: ServiceError.alreadySetUp)
        await serverHasTheFamily()
        #expect(await model.finish())
        #expect(app.setupNotice == .alreadySetUp)
        #expect(app.visibleSetupNotice == .alreadySetUp)
        let sent = await households.sent
        #expect(sent.map { $0.people[0].allergies } == [[], [.nuts]])
    }

    @Test func anErrorIsClearedWhenATryBegins() async {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.offline)
        _ = await model.finish()
        await households.fail(action: nil)
        await households.hold()
        let second = Task { await model.finish() }
        await eventually { await households.sent.count == 2 }
        #expect(model.error == nil)
        #expect(model.isSaving)
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 1)))
        #expect(await second.value)
    }

    @Test func theFamilyIsSentOnceAndSavingLastsUntilTheRefreshEnds() async {
        let model = await readyToFinish()
        await households.hold()
        let first = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        #expect(model.isSaving)
        #expect(await model.finish() == false)
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        #expect(model.isSaving)
        #expect(model.isSaved)
        #expect(saved == nil)
        #expect(await model.finish() == false)
        await households.resolveCurrent(0, with: .success(summary(memberCount: 1)))
        #expect(await first.value)
        #expect(!model.isSaving)
        #expect(await households.sent.count == 1)
    }

    @Test func aFailedReadAfterSavingIsSaidAndTryingAgainOnlyReads() async {
        let model = await readyToFinish()
        await households.fail(current: ServiceError.offline)
        #expect(await model.finish() == false)
        #expect(model.isSaved)
        #expect(!model.isSaving)
        #expect(model.error == ServiceError.offline.message)
        #expect(saved == nil)

        // Still no good.
        #expect(await model.finish() == false)
        #expect(model.error == ServiceError.offline.message)

        await households.fail(current: nil)
        await serverHasTheFamily()
        #expect(await model.finish())
        #expect(model.error == nil)
        #expect(app.phase == .ready)
        #expect(await households.sent.count == 1)
    }

    @Test func stayingOnSetupAfterSavingIsNeverSilent() async {
        let model = await readyToFinish()
        // The server still says there is nobody.
        #expect(await model.finish() == false)
        #expect(model.isSaved)
        #expect(app.loadError == nil)
        #expect(model.error == "Something went wrong. Try again.")
        #expect(await model.finish() == false)
        #expect(model.error == "Something went wrong. Try again.")
        #expect(await households.sent.count == 1)
    }

    @Test func aCancelledSaveSaysNothing() async {
        let model = await readyToFinish()
        await households.fail(action: CancellationError())
        #expect(await model.finish() == false)
        #expect(model.error == nil)
        #expect(!model.isSaved)
        #expect(!model.isSaving)
        #expect(saved == model.draft)
    }

    @Test func anUnknownFailureIsSaidInPlainWords() async {
        struct Odd: Error {}
        let model = await readyToFinish()
        await households.fail(action: Odd())
        #expect(await model.finish() == false)
        #expect(model.error == "Something went wrong. Try again.")
        #expect(saved == model.draft)
    }

    @Test func anUnexpectedFailureReadsTheHouseholdAgain() async {
        let model = await readyToFinish()
        let failure = ServiceError.unexpected("P0001 no_household")
        await households.fail(action: failure)
        #expect(await model.finish() == false)
        #expect(await households.calls == [.current, .finishSetup, .current])
        // Still in setup, so it is said here.
        #expect(app.phase == .setup)
        #expect(model.error == failure.message)
        #expect(!model.isSaving)
        #expect(!model.isSaved)

        // Such as when this adult left on another phone.
        await households.set(household: nil)
        #expect(await model.finish() == false)
        #expect(app.phase == .needsHousehold)
        #expect(model.error == nil, "It would be read out over the next screen")
    }

    @Test func aSignedOutFailureLeavesSetup() async {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.notSignedIn)
        await households.fail(current: ServiceError.notSignedIn)
        #expect(await model.finish() == false)
        #expect(app.phase == .signedOut)
        #expect(app.setupNotice == .signedOut)
        #expect(model.error == nil)
    }

    @Test func anOfflineFailureDoesNotReadAgain() async {
        let model = await readyToFinish()
        await households.fail(action: ServiceError.offline)
        #expect(await model.finish() == false)
        #expect(await households.calls == [.current, .finishSetup])
        #expect(model.error == ServiceError.offline.message)
    }

    // A read would take minutes to fail too, with "Saving" on screen and nothing to tap.
    @Test(arguments: [URLError.Code.timedOut, .cannotConnectToHost])
    func aSaveThatGetsNoAnswerSaysOfflineAndDoesNotReadAgain(code: URLError.Code) async {
        let model = await readyToFinish()
        await households.fail(action: URLError(code))
        #expect(await model.finish() == false)
        #expect(await households.calls == [.current, .finishSetup])
        #expect(model.error == ServiceError.offline.message)
        #expect(!model.isSaving)
        #expect(saved == model.draft)
    }

    enum Reply: CaseIterable {
        case worked, alreadySetUp, offline

        var failure: ServiceError? {
            switch self {
            case .worked: nil
            case .alreadySetUp: .alreadySetUp
            case .offline: .offline
            }
        }
    }

    @Test(arguments: Reply.allCases)
    func aReplyAfterASignOutChangesNothing(reply: Reply) async {
        let model = await readyToFinish()
        await households.fail(action: reply.failure)
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        await signOut()
        // The next account's, to see that the reply does not touch it.
        let next = SetupDraft(people: [DraftPerson(name: "Next")])
        next.save(to: defaults)
        await households.release()
        #expect(await finish.value == false)
        #expect(model.error == nil)
        #expect(!model.isSaved)
        #expect(!model.isSaving)
        #expect(app.setupNotice == .signedOut)
        #expect(saved == next)
    }

    @Test func aSignOutDuringTheReadSaysNothing() async {
        let model = await readyToFinish()
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await signOut()
        await households.resolveCurrent(0, with: .failure(ServiceError.offline))
        #expect(await finish.value == false)
        #expect(model.error == nil)
        #expect(saved == nil)
    }

    // MARK: 9. Nothing changes once it is on its way

    @Test func theDraftCannotBeWrittenToWhileItIsBeingSent() async {
        let model = await readyToFinish()
        let before = model.draft
        await households.fail(action: ServiceError.offline)
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        model.draft.people[0].allergies = [.nuts]
        await households.release()
        #expect(await finish.value == false)
        #expect(model.draft == before)
        #expect(model.allConfirmed)
        #expect(saved == before)
        // Once the try is over it can be changed again.
        model.draft.people[0].allergies = [.nuts]
        #expect(saved == model.draft)
    }

    private func tryToChangePeople(_ model: SetupModel) {
        let (first, second) = (model.draft.people[0].id, model.draft.people[1].id)
        let before = model.draft
        model.addPerson()
        model.removePerson(second)
        model.setMe(true, for: second)
        model.setMe(false, for: first)
        model.edit(first) { $0.allergies = [.nuts] }
        model.openPerson(first)
        model.closePerson()
        model.allConfirmed = false
        #expect(model.allConfirmed)
        model.back()
        model.next()
        #expect(model.draft == before)
        #expect(model.step == .confirm)
        #expect(model.openPersonID == nil)
    }

    @Test func peopleCannotChangeWhileSavingOrOnceSaved() async {
        let model = await model()
        model.addPerson()
        walk(model, to: .confirm)
        model.allConfirmed = true
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        tryToChangePeople(model)
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .failure(ServiceError.offline))
        #expect(await finish.value == false)
        #expect(!model.isSaving)
        #expect(model.isSaved)
        tryToChangePeople(model)
        #expect(saved == nil)
    }

    // MARK: 10. Done

    @Test func doneFromTheCheckGoesBackToItWithTheTickKeptWhenNothingChanged() async {
        let model = await readyToFinish()
        let id = model.draft.people[0].id
        model.openPerson(id)
        #expect(model.step == .family)
        model.closePerson()
        #expect(model.step == .confirm)
        #expect(model.openPersonID == nil)
        #expect(model.allConfirmed)
    }

    @Test func doneFromTheCheckGoesBackToItWithTheTickGoneAfterAnAllergyChange() async {
        let model = await readyToFinish()
        model.openPerson(model.draft.people[0].id)
        model.draft.people[0].allergies = [.nuts]
        model.closePerson()
        #expect(model.step == .confirm)
        #expect(!model.allConfirmed)
    }

    @Test func doneElsewhereStaysOnTheFamilyStep() async {
        let model = await readyToFinish()
        model.back()
        model.openPerson(model.draft.people[0].id)
        model.closePerson()
        #expect(model.step == .family)
        #expect(model.openPersonID == nil)
    }

    @Test func goingOnForgetsThatSomeoneWasOpenedFromTheCheck() async {
        let model = await readyToFinish()
        let id = model.draft.people[0].id
        model.openPerson(id)
        model.next()
        #expect(model.step == .together)
        model.back()
        model.openPerson(id)
        model.closePerson()
        #expect(model.step == .family)
    }

    @Test func removingSomeoneOpenedFromTheCheckGoesBackToIt() async {
        let model = await model()
        model.addPerson()
        model.draft.people[1].name = "Bo"
        walk(model, to: .confirm)
        model.allConfirmed = true
        let second = model.draft.people[1].id
        model.openPerson(second)
        model.removePerson(second)
        #expect(model.step == .confirm)
        #expect(model.openPersonID == nil)
        #expect(!model.allConfirmed)
    }

    @Test(arguments: ["", "  ", " \n "])
    func doneNeedsAName(name: String) async {
        let model = await readyToFinish()
        let id = model.draft.people[0].id
        model.openPerson(id)
        model.draft.people[0].name = name
        #expect(!model.canClosePerson)
        model.closePerson()
        #expect(model.openPersonID == id)
        #expect(model.step == .family)
        model.draft.people[0].name = "Sam"
        #expect(model.canClosePerson)
    }

    @Test func thereIsNothingToCloseWhenNobodyIsOpen() async {
        let model = await readyToFinish()
        #expect(!model.canClosePerson)
    }

    @Test func aNamelessPersonOnTheLastStepStopsItBeingSent() async {
        let model = await readyToFinish()
        model.draft.people[0].name = "  "
        model.allConfirmed = true
        #expect(model.allConfirmed)
        #expect(!model.canContinue)
        #expect(await model.finish() == false)
        #expect(await households.sent.isEmpty)
    }

    // MARK: 11. Removing

    @Test func theLastPersonCannotBeRemoved() async {
        let model = await model()
        let first = model.draft.people[0].id
        #expect(!model.canRemove(first))
        model.removePerson(first)
        #expect(model.draft.people.map(\.id) == [first])
        #expect(model.openPersonID == first)
        model.addPerson()
        #expect(model.canRemove(first))
        #expect(!model.canRemove(UUID()))
    }

    @Test func removingSomeoneWithANameOrAnAllergyAsksFirst() async {
        let model = await model()
        let id = model.draft.people[0].id
        #expect(!model.removalNeedsAsking(id))
        model.draft.people[0].name = "  "
        #expect(!model.removalNeedsAsking(id))
        model.draft.people[0].name = "Sam"
        #expect(model.removalNeedsAsking(id))
        model.draft.people[0].name = ""
        model.draft.people[0].allergies = [.egg]
        #expect(model.removalNeedsAsking(id))
        #expect(!model.removalNeedsAsking(UUID()))
    }

    // MARK: 12. Starting

    @Test func itIsStartingUntilDoneIsTapped() async {
        let model = await model()
        #expect(model.isStarting)
        model.closePerson()
        #expect(model.isStarting)
        model.draft.people[0].name = "Sam"
        #expect(model.isStarting)
        model.closePerson()
        #expect(!model.isStarting)
    }

    @Test func itIsNotStartingFromASavedDraft() async {
        SetupDraft(people: [DraftPerson()]).save(to: defaults)
        let model = await model()
        #expect(!model.isStarting)
    }

    @Test func itIsLockedWhileSavingAndOnceSaved() async {
        let model = await readyToFinish()
        #expect(!model.isLocked)
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        #expect(model.isLocked)
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 1)))
        #expect(await finish.value)
        #expect(model.isLocked)
    }

    /// "Plan my week".
    @Test func itCanBeFinishedOnceTickedAndNotWhileItIs() async {
        let model = await model()
        walk(model, to: .budget)
        #expect(!model.canFinish)
        model.next()
        #expect(!model.canFinish)
        model.allConfirmed = true
        #expect(model.canFinish)

        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        #expect(!model.canFinish)
        await households.release()
        await eventually { await households.heldCurrent == 1 }
        #expect(!model.canFinish)
        await households.resolveCurrent(0, with: .failure(ServiceError.offline))
        #expect(await finish.value == false)
        // Saved, but not read back.
        #expect(model.isLocked)
        #expect(model.canFinish)
    }

    // MARK: 13. Notices

    // The read after it fails and the app is closed. The draft is what says so next time.
    @Test func answersTheServerMayNotHaveAreStillThereAfterAClose() async {
        let model = await readyToFinish()
        model.draft.people[0].allergies = [.nuts]
        model.allConfirmed = true
        await households.fail(action: ServiceError.alreadySetUp)
        await households.fail(current: ServiceError.offline)
        #expect(await model.finish() == false)
        #expect(saved?.people[0].allergies == [.nuts])

        await households.fail(current: nil)
        await serverHasTheFamily()
        let auth = FakeSessions()
        let next = AppModel(auth: auth, households: households, defaults: defaults)
        Task { await next.start() }
        auth.send(true)
        await eventually { next.phase == .ready }
        #expect(next.visibleSetupNotice == .alreadySetUp)
        #expect(saved == nil)
    }

    // Such as a last keystroke, or an autocorrection, as the screen goes.
    @Test func anEditAfterSetupHasGoneIsNotWrittenBack() async {
        let model = await model()
        model.draft.people[0].allergies = [.nuts]
        await serverHasTheFamily()
        await app.refresh()
        #expect(app.phase == .ready)
        #expect(saved == nil)
        app.dismissSetupNotice()
        model.draft.people[0].name = "Sam"
        #expect(saved == nil)
        await app.refresh()
        #expect(app.setupNotice == nil)
    }

    // A session change can read the new family before the reply to the send arrives.
    @Test func aSuccessOwesNothingEvenWhenARefreshAnsweredFirst() async {
        let model = await readyToFinish()
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        auth.send(true)
        await eventually { await households.heldCurrent == 1 }
        await households.resolveCurrent(0, with: .success(summary(memberCount: 1)))
        await eventually { app.phase == .ready }
        #expect(app.setupNotice == .alreadySetUp)
        await households.release()
        await eventually { await households.heldCurrent == 2 }
        #expect(app.setupNotice == nil)
        await households.resolveCurrent(1, with: .success(summary(memberCount: 1)))
        #expect(await finish.value)
        #expect(app.setupNotice == nil)
        #expect(saved == nil)
    }

    // MARK: 14. Going back to the start

    private let offline = "You're offline. Check your connection and try again."
    private let wentWrong = "Something went wrong. Try again."

    /// Sam with a nut allergy and Leo, on the family step, and nobody's details open.
    private func withAnswers(patience: Duration = .seconds(10)) async -> SetupModel {
        SetupDraft(people: [
            DraftPerson(name: "Sam", allergies: [.nuts], isMe: true), DraftPerson(name: "Leo", age: .y),
        ]).save(to: defaults)
        return await model(patience: patience)
    }

    private func timesAsked(_ call: FakeHouseholds.Call) async -> Int {
        await households.calls.count { $0 == call }
    }

    /// Lets anything already started finish, before saying that nothing happened.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(30))
    }

    /// Reads the household while everything is held, and gives this answer.
    private func read(_ answer: HouseholdSummary?) async {
        let index = await households.heldCurrent
        let app = app
        let read = Task { await app.refresh() }
        await eventually { await households.heldCurrent == index + 1 }
        await households.resolveCurrent(index, with: .success(answer))
        _ = await read.value
    }

    /// Asks to go back, with everything held, and waits until the server has been asked to do it.
    private func beginLeaving(_ model: SetupModel) async -> Task<Void, Never> {
        let here = await households.household
        await households.hold()
        let index = await households.heldCurrent
        let leave = Task { await model.leaveSetup() }
        await eventually { await households.heldCurrent == index + 1 }
        await households.resolveCurrent(index, with: .success(here))
        await eventually { await timesAsked(.leave) == 1 }
        return leave
    }

    /// Whether there were answers on the phone as the leave was sent. Nil until it has been.
    private func watchTheLeave() async -> OSAllocatedUnfairLock<Bool?> {
        let (seen, suite) = (OSAllocatedUnfairLock<Bool?>(initialState: nil), suite)
        await households.onLeave {
            let isSaved = UserDefaults(suiteName: suite).map(SetupDraft.isSaved)
            seen.withLock { $0 = isSaved }
        }
        return seen
    }

    /// The first screen of all, and the family step with nobody open.
    @Test func theWayOutIsOnTheFirstScreenAndTheFamilyStep() async throws {
        let model = await model()
        #expect(model.isStarting && model.openPersonID != nil)
        #expect(model.canLeave)
        // With the name only half typed too: "Done" is not a way out of setup.
        model.draft.people[0].name = "Sam"
        #expect(model.canLeave)
        model.closePerson()
        #expect(model.canLeave)

        // "Done" is the way out of anyone's details opened later, their own among them.
        model.openPerson(model.draft.people[0].id)
        #expect(!model.canLeave)
        model.closePerson()
        #expect(model.canLeave)
        model.addPerson()
        #expect(!model.canLeave)
        model.removePerson(try #require(model.openPersonID))
        #expect(model.canLeave)
    }

    @Test(arguments: [SetupStep.together, .lunch, .snacks, .shop, .budget, .confirm])
    func thereIsNoWayOutFromTheLaterSteps(step: SetupStep) async {
        let model = await withAnswers()
        walk(model, to: step)
        #expect(!model.canLeave)
        await model.leaveSetup()
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .setup)
    }

    @Test func nobodyLeavesWhileTheFamilyIsBeingSavedOrOnceItHasBeen() async {
        let model = await readyToFinish()
        await households.hold()
        let finish = Task { await model.finish() }
        await eventually { await households.sent.count == 1 }
        // Whatever the screen may do.
        for _ in 0..<2 {
            #expect(model.isLocked && !model.canLeave)
            await model.leaveSetup()
            #expect(await timesAsked(.leave) == 0)
            if model.isSaving {
                await households.release()
                await eventually { await households.heldCurrent == 1 }
                await households.resolveCurrent(0, with: .failure(ServiceError.offline))
                #expect(await finish.value == false)
            }
        }
    }

    /// Another adult may have set it up since it was last read, so it is read again first.
    @Test func leavingClearsTheDraft() async throws {
        let model = await withAnswers()
        let hadAnswers = await watchTheLeave()
        await model.leaveSetup()
        #expect(app.phase == .needsHousehold)
        #expect(await households.calls == [.current, .current, .leave])
        // Or an app closed before the reply would bring one family's allergies into the next household.
        #expect(hadAnswers.withLock { $0 } == false, "They were still on the phone as it was sent")
        #expect(saved == nil)
        #expect(app.setupNotice == nil)
        #expect(model.leaveError == nil)

        // As a field lets go, iOS can still put its last word right.
        model.draft.people[0].name = "Samantha"
        #expect(saved == nil)

        // They start again with nobody.
        await households.set(household: summary(memberCount: 0))
        await app.refresh()
        #expect(app.phase == .setup)
        let next = SetupModel(app: app)
        #expect(next.isStarting)
        #expect(next.draft.people.map(\.name) == [""])
        #expect(next.draft.people.map(\.allergies) == [[]])
    }

    @Test(arguments: [false, true])
    func aFailedLeaveKeepsEveryAnswer(isFirstScreen: Bool) async throws {
        let model = isFirstScreen ? await model() : await withAnswers()
        model.draft.people[0].name = "Sam"
        model.draft.people[0].allergies = [.nuts, .egg]
        let (before, open) = (model.draft, model.openPersonID)
        #expect((open != nil) == isFirstScreen)
        await households.fail(.leave, with: ServiceError.offline)
        let hadAnswers = await watchTheLeave()
        await model.leaveSetup()
        #expect(hadAnswers.withLock { $0 } == false)
        #expect(model.leaveError == offline)
        #expect(app.phase == .setup)
        #expect(model.draft == before)
        #expect(saved == before)
        #expect(app.setupNotice == nil)
        #expect(model.openPersonID == open)

        // Everything works again as it did.
        #expect(!model.isLocked && !model.isLeaving && model.canLeave)
        model.draft.people[0].name = "Samuel"
        #expect(saved?.people[0].name == "Samuel")

        await households.fail(.leave, with: nil)
        await model.leaveSetup()
        #expect(model.leaveError == nil)
        #expect(app.phase == .needsHousehold)
        #expect(saved == nil)
    }

    /// The reply was lost, and the leave never got there.
    @Test func aLostReplyKeepsEveryAnswerIfTheyAreStillIn() async {
        let model = await withAnswers()
        let (before, here) = (model.draft, await households.household)
        let leave = await beginLeaving(model)
        #expect(saved == nil)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await eventually { await households.heldCurrent == 2 }
        #expect(saved == nil, "Whether they are out is not known yet")
        await households.resolveCurrent(1, with: .success(here))
        await leave.value
        #expect(model.leaveError == offline)
        #expect(app.phase == .setup)
        #expect(model.draft == before)
        #expect(saved == before)
        #expect(app.setupNotice == nil)
    }

    /// The household is read twice after a lost reply. The first answer is that they are still in it, and
    /// before anything is made of that the second is that they are not.
    @Test(arguments: [false, true])
    func theAnswersAreNotPutBackForTheNextHousehold(isInAnother: Bool) async throws {
        let model = await withAnswers()
        let here = try #require(await households.household)
        let leave = await beginLeaving(model)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await eventually { await households.heldCurrent == 2 }
        let app = app
        // Only a change is seen, so it has another name.
        withObservationTracking { _ = app.householdID } onChange: {
            Task { @MainActor in await app.refresh() }
        }
        let renamed = HouseholdSummary(id: here.id, name: "The Smiths", memberCount: 0, myMemberID: nil)
        await households.resolveCurrent(1, with: .success(renamed))
        await eventually { await households.heldCurrent == 3 }
        #expect(app.householdID == here.id)
        #expect(model.isLeaving, "It did not wait for the second")
        #expect(saved == nil)

        let next = isInAnother ? summary(memberCount: 0) : nil
        await households.resolveCurrent(2, with: .success(next))
        await leave.value
        #expect(app.phase == (isInAnother ? .setup : .needsHousehold))
        #expect(app.householdID == next?.id)
        #expect(saved == nil, "One family's allergies are in another's setup")
        #expect(app.setupNotice == nil)
    }

    /// What was on the phone comes back as it was: nothing from a first screen that nobody has touched, and
    /// what an update can no longer read.
    @Test(arguments: [nil, Data("old".utf8)])
    func aFailedLeaveSavesNothingThatWasNotThere(stored: Data?) async {
        if let stored { defaults.set(stored, forKey: "setupDraft.v1") }
        let model = await model()
        #expect(model.isStarting)
        await households.fail(.leave, with: ServiceError.offline)
        await model.leaveSetup()
        #expect(model.leaveError == offline)
        #expect(defaults.data(forKey: "setupDraft.v1") == stored)
    }

    enum NothingSent: CaseIterable { case notRead, tooSlow, setUpByAnotherAdult }

    /// The answers are never off the phone if the leave is not sent.
    @Test(arguments: NothingSent.allCases)
    func theAnswersStayOnThePhoneUntilTheLeaveIsSent(why: NothingSent) async {
        let model = await withAnswers(patience: why == .tooSlow ? .milliseconds(100) : .seconds(10))
        let (before, here) = (model.draft, await households.household)
        await households.hold()
        let leave = Task { await model.leaveSetup() }
        await eventually { await households.heldCurrent == 1 }
        #expect(model.isLeaving)
        #expect(saved == before)
        switch why {
        case .notRead:
            await households.resolveCurrent(0, with: .failure(ServiceError.offline))
        case .tooSlow:
            break
        case .setUpByAnotherAdult:
            await households.resolveCurrent(0, with: .success(here.map {
                HouseholdSummary(id: $0.id, name: $0.name, memberCount: 2, myMemberID: nil)
            }))
        }
        await leave.value
        #expect(await timesAsked(.leave) == 0)
        // The other adult's family counts, and that these answers have gone is said, as it always is.
        #expect(saved == (why == .setUpByAnotherAdult ? nil : before))
        #expect(app.setupNotice == (why == .setUpByAnotherAdult ? .alreadySetUp : nil))
        await households.stopHolding()
    }

    /// Another adult finishes setting it up while the leave is out, and then it fails. The answers stay off the
    /// phone, and that they have gone is said, once.
    @Test func anotherAdultsFamilyEndsItWhileTheyAreLeaving() async {
        let model = await withAnswers()
        let theirs = await households.household.map {
            HouseholdSummary(id: $0.id, name: $0.name, memberCount: 2, myMemberID: nil)
        }
        let leave = await beginLeaving(model)
        await read(theirs)
        #expect(app.phase == .ready)
        #expect(app.setupNotice == .alreadySetUp)
        app.dismissSetupNotice()
        await read(theirs)
        #expect(app.setupNotice == nil)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await eventually { await households.heldCurrent == 4 }
        await households.resolveCurrent(3, with: .success(theirs))
        await leave.value
        #expect(saved == nil)
        #expect(app.setupNotice == nil)
        #expect(model.leaveError == nil)
    }

    /// A read shows that they are out, and in a family that is set up already. They chose to clear the answers,
    /// so nothing is said about those.
    @Test func nothingIsSaidOfTheAnswersInTheFamilyTheyAreInByNow() async {
        let model = await withAnswers()
        let leave = await beginLeaving(model)
        await read(summary(memberCount: 3))
        #expect(app.phase == .ready)
        #expect(app.setupNotice == nil)
        await households.release()
        await leave.value
        #expect(app.phase == .ready)
        #expect(app.setupNotice == nil)
        #expect(saved == nil)
    }

    /// Signed out and in again, they go back a second time. The first one fails only now, and it does not put
    /// these answers back on the phone while the second is out.
    @Test func aFailureFromTheLastSessionPutsNothingBack() async {
        let model = await withAnswers()
        let here = await households.household
        let old = await beginLeaving(model)
        await signOut()
        auth.send(true)
        await eventually { await households.heldCurrent == 2 }
        await households.resolveCurrent(1, with: .success(here))
        await eventually { app.phase == .setup }
        let next = SetupModel(app: app)
        next.draft.people[0].name = "Ana"
        let new = Task { await next.leaveSetup() }
        await eventually { await households.heldCurrent == 3 }
        await households.resolveCurrent(2, with: .success(here))
        await eventually { await timesAsked(.leave) == 2 }
        #expect(saved == nil)

        await households.fail(.leave, with: ServiceError.offline)
        await households.releaseFirst()
        await old.value
        #expect(saved == nil)
        #expect(next.isLeaving)
        // The household is read again for it, and they are still in.
        await eventually { await households.heldCurrent == 4 }
        await households.resolveCurrent(3, with: .success(here))
        await settle()
        #expect(saved == nil)
        #expect(next.isLeaving)
        await households.fail(.leave, with: nil)
        await households.release()
        await new.value
        #expect(app.phase == .needsHousehold)
        #expect(saved == nil)
    }

    /// They are out of it already, and in a family. That is not what they asked to leave, and there is nothing
    /// to tell them, as they said that the answers could go.
    @Test func aFamilyTheyHaveJoinedSinceIsNotLeft() async {
        let model = await withAnswers()
        await households.set(household: summary(memberCount: 3))
        await model.leaveSetup()
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .ready)
        #expect(saved == nil)
        #expect(app.setupNotice == nil)
        #expect(model.leaveError == nil)
    }

    /// Another adult has set it up since it was last read, and leaving it now could delete their family. The app
    /// goes on to it, and has its own words for that.
    @Test func aHouseholdSetUpByAnotherAdultIsNotLeft() async {
        let model = await withAnswers()
        let here = await households.household
        await households.set(household: here.map {
            HouseholdSummary(id: $0.id, name: $0.name, memberCount: 2, myMemberID: nil)
        })
        await model.leaveSetup()
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .ready)
        #expect(app.setupNotice == .alreadySetUp)
        #expect(model.leaveError == nil)
        #expect(!model.isLeaving)
    }

    @Test(arguments: [ServiceError.offline, .unexpected("what the server said")])
    func nothingIsLeftWhenTheHouseholdCannotBeRead(failure: ServiceError) async {
        let model = await withAnswers()
        let before = model.draft
        await households.fail(current: failure)
        await model.leaveSetup()
        #expect(model.leaveError == failure.message)
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .setup)
        #expect(saved == before)
        #expect(!model.isLocked)

        // No leave was sent. So if the household goes later on by itself, the answers stay.
        await households.fail(current: nil)
        await households.set(household: nil)
        await app.refresh()
        #expect(app.phase == .needsHousehold)
        #expect(saved == before)
    }

    @Test func aReadThatNeverAnswersIsGivenUpOn() async {
        let model = await withAnswers(patience: .milliseconds(100))
        let before = model.draft
        await households.hold()
        await model.leaveSetup()
        #expect(model.leaveError == offline)
        #expect(!model.isLocked)
        #expect(saved == before)

        // The answer comes after all. That is too late to leave on, whatever it says.
        await households.resolveCurrent(0, with: .success(households.household))
        await settle()
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .setup)
        #expect(saved == before)
    }

    /// They are out already: they left on another device, say. They have said that the answers can go.
    @Test func beingOutAlreadyIsAsGoodAsLeaving() async {
        let model = await withAnswers()
        await households.set(household: nil)
        await model.leaveSetup()
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .needsHousehold)
        #expect(saved == nil)
        #expect(app.setupNotice == nil)
        #expect(model.leaveError == nil)
    }

    /// Or in another one that is still to be set up. It is not what they asked to leave, and the answers
    /// that they said could go don't go into it.
    @Test func aHouseholdTheyDidNotAskAboutIsNotLeft() async {
        let model = await withAnswers()
        await households.set(household: summary(memberCount: 0))
        await model.leaveSetup()
        #expect(await timesAsked(.leave) == 0)
        #expect(app.phase == .setup)
        #expect(saved == nil)
        #expect(model.leaveError == nil)
        model.draft.people[0].name = "Samantha"
        #expect(saved == nil, "The answers for one household were saved for the next")
    }

    /// The server did it, and only the reply was lost.
    @Test func aLeaveThatWorkedAfterAllSaysNothing() async {
        let model = await withAnswers()
        let leave = await beginLeaving(model)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await eventually { await households.heldCurrent == 2 }
        #expect(model.isLeaving, "Whether they are out is not known yet")
        await households.resolveCurrent(1, with: .success(nil))
        await leave.value
        #expect(app.phase == .needsHousehold)
        #expect(saved == nil)
        #expect(model.leaveError == nil)
    }

    /// As above, but whether they are out can't be read for a while either.
    @Test func whetherTheyAreOutIsNotWaitedForForEver() async {
        let model = await withAnswers(patience: .milliseconds(100))
        let before = model.draft
        let leave = await beginLeaving(model)
        await households.fail(.leave, with: ServiceError.offline)
        await households.release()
        await leave.value
        #expect(model.leaveError == offline)
        #expect(!model.isLocked)
        // They have been told that they are still in setup.
        #expect(saved == before)
        await households.resolveCurrent(1, with: .success(nil))
        await eventually { app.phase == .needsHousehold }
        #expect(saved == nil)
    }

    /// A read shows that they are out before the reply comes, and they start again.
    @Test(arguments: [false, true])
    func aLateReplySaysNothingInTheNextHousehold(fails: Bool) async {
        let model = await withAnswers()
        let leave = await beginLeaving(model)
        if fails { await households.fail(.leave, with: ServiceError.offline) }
        await read(nil)
        #expect(saved == nil)
        await read(summary(memberCount: 0))
        let next = SetupModel(app: app)
        next.draft.people[0].name = "Ana"
        await households.release()
        if fails {
            await eventually { await households.heldCurrent == 4 }
            await households.resolveCurrent(3, with: .failure(ServiceError.offline))
        }
        await leave.value
        #expect(model.leaveError == nil)
        #expect(app.phase == .setup)
        #expect(saved?.people.map(\.name) == ["Ana"])
        model.draft.people[0].name = "Samantha"
        #expect(saved?.people.map(\.name) == ["Ana"], "The old answers were saved for the next household")
    }

    /// It joined a leave that was already out, about the household before this one.
    @Test func aLeaveThatWasAboutAnotherHouseholdIsAFailure() async throws {
        await households.set(household: summary(memberCount: 3))
        let app = app
        Task { await app.start() }
        auth.send(true)
        await eventually { app.phase == .ready }
        await households.hold()
        let old = Task { try await app.leaveHousehold() }
        await eventually { await timesAsked(.leave) == 1 }
        await read(nil)
        let started = summary(memberCount: 0)
        await read(started)
        let model = SetupModel(app: app)
        model.draft.people[0].name = "Sam"

        let leave = Task { await model.leaveSetup() }
        await eventually { await households.heldCurrent == 3 }
        await households.resolveCurrent(2, with: .success(started))
        await settle()
        #expect(model.isLeaving)
        #expect(saved?.people.map(\.name) == ["Sam"], "Nothing has been sent for this one")
        await households.release()
        try await old.value
        await leave.value
        #expect(await timesAsked(.leave) == 1)
        #expect(app.phase == .setup)
        #expect(model.leaveError == wentWrong)
        #expect(saved?.people.map(\.name) == ["Sam"])
    }

    @Test func nothingChangesWhileTheyAreLeavingAndASecondTapSendsNothing() async {
        let model = await withAnswers()
        let before = model.draft
        let leave = await beginLeaving(model)
        #expect(model.isLeaving && model.isLocked && !model.canLeave)
        await model.leaveSetup()
        #expect(await households.heldCurrent == 1)

        let (sam, leo) = (model.draft.people[0].id, model.draft.people[1].id)
        model.draft.people[0].allergies = []
        model.edit(sam) { $0.name = "Samantha" }
        model.setMe(true, for: leo)
        model.addPerson()
        model.removePerson(leo)
        model.openPerson(leo)
        model.next()
        #expect(model.draft == before)
        #expect(saved == nil)
        #expect(model.step == .family)
        #expect(model.openPersonID == nil)

        await households.release()
        await leave.value
        #expect(await timesAsked(.leave) == 1)
        #expect(app.phase == .needsHousehold)
        #expect(!model.isLeaving)
    }

    /// The first screen, with "Done" and the way back both on it.
    @Test func doneDoesNothingWhileTheyAreLeaving() async throws {
        let model = await model()
        model.draft.people[0].name = "Sam"
        let leave = await beginLeaving(model)
        let me = try #require(model.openPersonID)
        model.closePerson()
        #expect(model.openPersonID == me)
        #expect(model.isStarting)
        await households.release()
        await leave.value
    }

    enum Moment: CaseIterable { case whileReading, whileLeaving, whileLeavingInVain, whileReadingAgain }

    /// Signed out in the middle of it, wherever it had got to. Nothing is sent for whoever signs in next, who
    /// may be the same person in the same household.
    @Test(arguments: Moment.allCases, [false, true])
    func aSignOutWhileLeavingEndsIt(moment: Moment, isSameHousehold: Bool) async {
        let model = await withAnswers()
        let here = await households.household
        let leave: Task<Void, Never>
        if moment == .whileReading {
            await households.hold()
            leave = Task { await model.leaveSetup() }
            await eventually { await households.heldCurrent == 1 }
        } else {
            leave = await beginLeaving(model)
            if moment == .whileReadingAgain {
                await households.fail(.leave, with: ServiceError.offline)
                await households.release()
                await eventually { await households.heldCurrent == 2 }
            }
        }
        await signOut()
        #expect(app.setupNotice == .signedOut)
        #expect(saved == nil)

        // The next person's household is read, and it is still to be set up too.
        auth.send(true)
        let index = moment == .whileReadingAgain ? 2 : 1
        await eventually { await households.heldCurrent == index + 1 }
        let theirs = isSameHousehold ? here : summary(memberCount: 0)
        await households.resolveCurrent(index, with: .success(theirs))
        await eventually { app.phase == .setup }
        let sent = await timesAsked(.leave)
        let next = SetupModel(app: app)
        next.draft.people[0].name = "Ana"

        // What was being waited for answers only now.
        await households.set(household: here)
        if moment == .whileLeavingInVain {
            await households.fail(.leave, with: ServiceError.offline)
            // Theirs is read again after this one.
            await households.set(household: theirs)
        }
        await households.stopHolding()
        await leave.value
        await settle()
        #expect(await timesAsked(.leave) == sent)
        #expect(model.leaveError == nil)
        #expect(!next.isLocked)
        #expect(saved?.people.map(\.name) == ["Ana"], "The old answers came back for the next person")
        #expect(app.setupNotice == .signedOut)
    }
}
