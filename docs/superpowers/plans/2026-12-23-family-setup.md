# Family Setup (Laying the Table) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A parent sets up their family in seven steps round the family table, sees every allergy written out, and is always told when answers could not be kept.

**Architecture:** One view, `SetupFlowView`, holds all seven steps, so plates can slide between them and typing survives a window changing shape. A custom `Layout` places two things, the table and the sheet, as sheet below, card beside or card under. The people, dishes and "Add a person" are laid out by a second `Layout` from a pure function that says who sits where. The rules stay in `SetupModel`. `AppModel` is the only place that throws an unsent draft away, and it owes a notice whenever it does.

**Tech Stack:** Swift 6, SwiftUI, iOS 26 SDK, XcodeGen, Swift Testing, XCUITest.

**Spec:** `docs/superpowers/specs/2026-12-23-family-setup-design.md`, with its pictures. It carries on from `2026-12-22-welcome-screens-design.md`. This replaces what was left of Task 8 in `2026-12-20-plan-3-ios-foundation.md`.

## Global Constraints

- iOS 26 minimum. iPhone and iPad, one universal target. iPhone is portrait only.
- No dependencies other than `supabase-swift`. No new pictures.
- Never build or test against the live database. UI tests use the offline launch arguments only. No Supabase calls in this plan.
- Colours, radii and spacing come only from the generated `Tokens.swift`, which does not change. SF Pro with Dynamic Type for text, Rubik for headings, names and figures only.
- Words, letters and dashed outlines straight on the cloth use `Palette.ink`. Red never goes straight on the cloth.
- Motion respects Reduce Motion (`Motion.spring(_:)`): plates fade instead of sliding.
- Everything you tap is at least 44 points. Nothing rests on colour alone. Dishes, and people who are only decoration, are hidden from VoiceOver.
- No name, allergy or error is ever cut off or made smaller.
- Copy is exactly the spec's. UK English, no em dashes, in copy, comments and commits.
- Allergy data is on the phone only in the setup draft. Nothing else that is stored may hold any.
- Nothing can be changed while `isSaving`, or once `isSaved`.
- The welcome screens keep their look and their tests.
- No model identifiers in repo files. Commits go to `claude/charming-ride-n7dety` only.
- The Mac has 8 GB of memory: one build or simulator run at a time. The iPad Pro 11-inch simulator is signed in as Jonny: never uninstall the app there or erase it.

**Test commands** are in the implementer rules (`t.sh`). UNIT means `-only-testing:MealPlannerTests/<Suite>`, UI means `-only-testing:MealPlannerUITests/<Class>/<test>`.

## Review Focus

1. **An allergy added after a lost reply, and then the app is closed.** The next launch finds a family and drops the draft. The parent must be told. (Task 1.)
2. **Nine people on the smallest iPhone.** "Add a person" and "That's everyone" are both reachable, and no place touches another. (Task 2.)
3. **A name of spaces, one emoji, or a single very long word.** Spaces are no name. An emoji shows whole on the plate. A long word moves everyone into the list. (Tasks 2 and 3.)
4. **The iPad is turned, or its window resized, while a name is being typed.** The name, the step and whose details are open all stay. (Task 3.)
5. **"Plan my week" tapped twice, or Back tapped while it saves.** One save, and no way off the screen until it answers. (Task 5.)

---

### Task 1: The rules still missing, and the two notices

**Files:**
- Modify: `ios/MealPlanner/Features/Setup/SetupModel.swift`, `ios/MealPlanner/App/AppModel.swift`, `ios/MealPlanner/App/RootView.swift`, `ios/MealPlanner/Model/SetupDraft.swift`, `ios/MealPlanner/Debug/OfflineHouseholds.swift`
- Create: `ios/MealPlanner/App/SetupNotice.swift`, `ios/MealPlannerUITests/SetupNoticeTests.swift`
- Test: `ios/MealPlannerTests/SetupModelTests.swift`, `ios/MealPlannerTests/AppModelTests.swift`

**Interfaces:**

```swift
/// Something a parent must be told once their setup answers have been thrown away unsent.
enum SetupNotice: String {
    case alreadySetUp, signedOut
    var title: String     // "Your family was already set up" / "You were signed out"
    var message: String   // "We kept those answers, not the ones you just gave. Check everyone's allergies."
                          // "We cleared the answers you'd given, to keep them private. Sign in again, then check everyone's allergies."
}

// AppModel
let defaults: UserDefaults                               // was private
private(set) var setupNotice: SetupNotice?               // stored under "setupNotice.v1", read at init
var visibleSetupNotice: SetupNotice?                     // see the table
func dismissSetupNotice()
func setupWasSaved()                                     // the server took this draft: clear it, owe nothing

// SetupDraft
static func isSaved(in defaults: UserDefaults) -> Bool   // true even if the data can't be read

// SetupModel
init(app: AppModel)                                      // uses app.defaults
var isLocked: Bool                                       // isSaving || isSaved, now readable
private(set) var isStarting: Bool                        // no draft was saved, and Done has not been tapped yet
func openPerson(_ id: DraftPerson.ID)                    // no longer takes nil
var canClosePerson: Bool                                 // the open person has a name that is not only spaces
func closePerson()                                       // Done
func canRemove(_ id: DraftPerson.ID) -> Bool             // more than one person
func removalNeedsAsking(_ id: DraftPerson.ID) -> Bool    // they have a name, or any allergy
```

`wasAlreadySetUp` goes: `AppModel` owns this now. Nothing but `AppModel` calls `SetupDraft.clear`.

| When | Then |
|---|---|
| The phase becomes `.pickMe` or `.ready` with a draft saved | Clear it, owe `.alreadySetUp` |
| Signing out, or launching signed out, with a draft saved or `.alreadySetUp` still owed | Clear the draft, owe `.signedOut` |
| `finish()` succeeds | `setupWasSaved()`, which also withdraws an `.alreadySetUp` that a refresh raised while the reply was on its way |
| `finish()` gets `.alreadySetUp` | The draft stays on disk, so the phase change above owes the notice even if the next read fails and the app is closed |
| `visibleSetupNotice` | `.alreadySetUp` only in `.ready`, `.signedOut` only in `.signedOut`, neither while `showsAlreadyInHousehold` |

Other rules: `openPerson` from `.confirm` remembers it. `closePerson()`, and removing that person, then go back to `.confirm`; `next()` and `back()` forget it. `closePerson()` does nothing while `canClosePerson` is false. `removePerson` does nothing when `canRemove` is false. On `.confirm`, `canContinue` needs the tick **and** `draft.canLeaveFamilyStep`.

`RootView` shows the notice as a system alert with the title, the message and "OK".

Offline launches (`offlineModel`) get their own `UserDefaults(suiteName: "offline")`, emptied at launch unless `-keepsAnswers` is given, so a UI test never reads or writes a real draft. New arguments, documented in its comment:

| Argument | Effect |
|---|---|
| `-signedIn setup` | In a household with nobody in it, so straight into setup |
| `-signedIn setupfails` | The same; the first `finishSetup` throws `.offline`, the next works |
| `-signedIn setupexists` | The same; `finishSetup` throws `.alreadySetUp`, and `current()` then finds a family |
| `-signedIn family` | In a household with a family, so straight to Ready |
| `-setupDraft four` | Saves a draft first: Sam (me, adult), Alex (adult), Leo (age 4 to 6, nuts), Mia (toddler, dairy) |
| `-setupDraft five`, `nine` | `four` and Ivy (7 to 10); then Noah (11 to 14, gluten and sesame), Grandma, Grandad (adults), Rose (toddler) |
| `-setupDraft longname` | Sam (me) and Christopherson (adults) |

`OfflineHouseholds.finishSetup` otherwise makes the household the draft's: `memberCount`, and `myMemberID` when someone is me.

- [ ] **Step 1: Write the failing unit tests.** In `AppModelTests`: the five draft tests also check `setupNotice`; and

```swift
@Test func anUnsentDraftIsNeverDroppedInSilence() async            // draft, then .ready: .alreadySetUp owed, visible, draft gone
@Test func theNoticeOutlivesTheApp() async                         // a second AppModel on the same defaults still owes and shows it
@Test func theNoticeIsSaidOnce() async                             // dismissed: nil here and in a second AppModel
@Test func anAdultWhoMustPickFirstIsToldAfterwards() async         // .pickMe: owed, not visible; .ready: visible
@Test func signingOutPartWayIsSaid() async                         // .signedOut owed and visible, draft gone
@Test func launchingSignedOutWithADraftIsSaid() async
@Test func signingOutBeforeOKChangesTheNotice() async              // .alreadySetUp owed, sign out: .signedOut
@Test func signingOutWithNothingUnsentSaysNothing() async
@Test func theOtherAlertGoesFirst() async                          // showsAlreadyInHousehold: not visible until it is false
@Test func theStoredNoticeHoldsNoAllergy() async                   // defaults' only setup key is "setupNotice.v1" == "alreadySetUp"
```

  In `SetupModelTests`: `finish()` against `.alreadySetUp` with an allergy added after a lost reply leaves `.alreadySetUp` owed; the same when the read after it fails and a new `AppModel` then starts; a plain success owes nothing, also when a refresh answered first; Done from the check goes back to the check with the tick gone after an allergy change, and with it kept after no change; removing someone opened from the check goes back to the check; a nameless person on the last step means `canContinue == false` and `finish()` sends nothing; Done does nothing for "" and "  "; the last person can't be removed; `removalNeedsAsking` for no name and no allergy (false), a name (true), an allergy only (true); `isStarting` true, then false after Done, and false from a saved draft.
- [ ] **Step 2: Run** UNIT `AppModelTests` and `SetupModelTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the model changes. **Step 4: Run** again. Expected: PASS.
- [ ] **Step 5: Write `SetupNoticeTests`**, then the alert and the offline arguments: `-signedOut -setupDraft four` shows "You were signed out" with its message; OK; relaunch with `-signedOut -keepsAnswers`: not shown. `-signedIn family -setupDraft four` shows "Your family was already set up"; relaunch with `-signedIn family -keepsAnswers` **without** tapping OK: shown again; OK; relaunch: not shown. Keep a picture of each.
- [ ] **Step 6: Run** the new UI tests, then every unit test. Expected: PASS, no warnings.
- [ ] **Step 7: Commit**: "Setup: say so whenever answers can't be kept"

---

### Task 2: The table, the sheet, and the family step

At every size: iPhone, iPad and the largest text.

**Files:**
- Create in `ios/MealPlanner/Features/Setup/`: `SetupFlowView.swift` (the seven steps on one screen), `SetupLayout.swift` (table and sheet), `Seating.swift` (who sits where, and its `Layout`), `SetupTable.swift` (what is on the table for each step), `SetupPlace.swift` (one person's place, its label and what VoiceOver says), `FamilyStep.swift`
- Create: `ios/MealPlanner/Design/Components/PlateDisc.swift`, taken out of `PlaceSetting`
- Modify: `PlaceSetting.swift`, `TableScreen.swift` (share the sheet or card shape), `TableLayout.swift` (scene `.setup`: no dishes), `RootView.swift` (`.setup` has the backdrop and shows `SetupFlowView`), `HouseholdTests.testStartingAHousehold`
- Test: `ios/MealPlannerTests/SeatingTests.swift`, `SetupLayoutTests.swift`, `SetupPlaceTests.swift`; `ios/MealPlannerUITests/SetupFlowTests.swift`

**Interfaces:**

```swift
struct Seat: Equatable { let row: Int; let column: Int }         // columns 0, 1, 2
enum Seating {
    /// Up to four sit in the outer columns, two to a row, with the dish and then "Add" in the middle one.
    /// From five they fill the rows in reading order round the dish, which has the middle of the second row.
    static func seats(for count: Int) -> [Seat]
    /// The next seat after the last person. In the middle column when it would be alone in its row. Nil up to four.
    static func addSeat(for count: Int) -> Seat?
}
struct SetupLayout: Layout {
    enum Shape { case sheet, cardBeside, cardUnder }
    static func shape(for size: CGSize) -> Shape                 // under 600 wide; wider than tall; the rest
    /// What the sheet leaves, never less than `minimum` or more than `drawn`.
    static func tableHeight(available: CGFloat, drawn: CGFloat, minimum: CGFloat, sheet: CGFloat) -> CGFloat
}
struct PlateDisc: View {                                         // the coloured circle in its ring
    init(name: String, index: Int, diameter: CGFloat, isBusy: Bool = false, isEmpty: Bool = false)
}   // isEmpty: a dashed ink outline and an ink letter, no plate. A blank name shows the symbol "person.fill".
func allergyTag(_ allergies: Set<Allergen>) -> String?           // nil, "Nuts", "3 allergies"
func placeDescription(_ person: DraftPerson) -> String           // for VoiceOver
```

**On an iPhone**, everything is in one scroll view: a bar on the cloth (the seven `StepDots` in a pill, "Back" in another on the left from step 2), the table, and the sheet, which reaches the bottom with its button at the foot. The sheet's top as drawn, on a screen 852 tall and scaled to others: family 578, meals 590, lunch 556, snacks 348, supermarket 308, budget 440, check 244, a person 196.

**Sizes.** Plates 84 and dish 150, or 68 and 128 on a screen under 700 tall. Names `Rubik` 18 semibold, on up to two lines. Labels are `captionText` on `Palette.card`: allergy (red, with `exclamationmark.triangle.fill`), or else "You". On a card's table: plates 128, dish 250, names 24.

**On an iPad** the bar moves into the card. Beside the table it is 446 wide, 40 from the edge and centred in height. Under it, 560 wide and 60 from the bottom.

**As a list.** At the accessibility text sizes, or when one word of a name is wider than its place, the table is a strip with dishes only, and the sheet has a row for each person (initial, name, allergies in full) and an outlined "Add a person" above "That's everyone". Measure the word as `PlaceSetting.WidestWord` does.

Until Tasks 3 to 5 add them, a person's details and the later steps show only the sheet's title, so that the app builds and moves through the steps.

- [ ] **Step 1: Write the failing unit tests**

```swift
struct SeatingTests {
    @Test func fourSitRoundTheDish() {
        #expect(Seating.seats(for: 4) == [Seat(row: 0, column: 0), Seat(row: 0, column: 2),
                                          Seat(row: 1, column: 0), Seat(row: 1, column: 2)])
        #expect(Seating.addSeat(for: 4) == nil)
    }
    @Test func sevenLeaveTheMiddleForTheDish() {
        #expect(Seating.seats(for: 7) == [Seat(row: 0, column: 0), Seat(row: 0, column: 1), Seat(row: 0, column: 2),
                                          Seat(row: 1, column: 0), Seat(row: 1, column: 2),
                                          Seat(row: 2, column: 0), Seat(row: 2, column: 1)])
        #expect(Seating.addSeat(for: 7) == Seat(row: 2, column: 2))
    }
    @Test(arguments: [5, 8]) func aloneInItsRowAddIsInTheMiddle(count: Int) {
        #expect(Seating.addSeat(for: count)?.column == 1)
    }
    @Test(arguments: 1...20) func nobodySharesASeatOrTakesTheDishs(count: Int) {
        let taken = Seating.seats(for: count).map { "\($0)" } + [Seating.addSeat(for: count)].compactMap { $0 }.map { "\($0)" }
        #expect(Set(taken).count == taken.count && Seating.seats(for: count).count == count)
        #expect(count < 5 || !taken.contains("\(Seat(row: 1, column: 1))"))
    }
}
struct SetupLayoutTests {
    @Test func shapes() {   // 393x852 and 599x1000 sheet; 1210x834 cardBeside; 834x1210 and 600x600 cardUnder
    }
    @Test func theTableGivesWayFirst() {
        #expect(SetupLayout.tableHeight(available: 852, drawn: 578, minimum: 300, sheet: 250) == 578)
        #expect(SetupLayout.tableHeight(available: 852, drawn: 578, minimum: 300, sheet: 400) == 452)
        #expect(SetupLayout.tableHeight(available: 667, drawn: 578, minimum: 300, sheet: 500) == 300)
    }
}
struct SetupPlaceTests {
    @Test func theTagNamesOneAndCountsMore() {   // [] nil, [.nuts] "Nuts", [.nuts, .dairy, .egg] "3 allergies"
    }
    @Test func voiceOverHearsEveryAllergy() {
        // "Sam, you, teen or adult, no allergies"; "Leo, age 4 to 6, allergies: nuts";
        // "Noah, age 11 to 14, allergies: gluten, sesame"; no name: "Someone with no name yet, teen or adult, no allergies"
    }
}
```

- [ ] **Step 2: Run** them. Expected: FAIL. **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Write UI tests** in `SetupFlowTests`, launched with `-signedIn setup -setupDraft <who>`:
  - `testFamilyStep`, for `four`, `five` and `nine`: every place and "Add a person" is hittable (by `reveal`), no two of their frames intersect, none meets the sheet's title, and "That's everyone" is reachable and enabled. Picture of each.
  - `testFamilyStepAtTheLargestTextSize` (`five`, dark, AX5) and `testALongNameMakesAList` (`longname`): rows named by `placeDescription`, and both buttons reachable.
  - `testStartingAHousehold` now expects "Let's set up your family".
- [ ] **Step 6: Run** the new tests on the iPhone, then `testFamilyStep` on the iPad both ways up. Look at every picture beside the spec's: main steps, smallest iPhone, iPad, largest text, seven at home. Then every unit test and the welcome screens' `HouseholdTests/testJoinLight`.
- [ ] **Step 7: Commit**: "Setup: the family round the table"

---

### Task 3: One person's details

**Files:**
- Create: `ios/MealPlanner/Features/Setup/PersonDetails.swift`
- Modify: `SetupFlowView.swift`, `SetupTable.swift`, `FamilyStep.swift`, `ios/MealPlanner/Design/Components/ChoiceChip.swift`
- Test: `ios/MealPlannerTests/SetupFlowViewTests.swift` (hosted), `ios/MealPlannerUITests/SetupFlowTests.swift`

**Interfaces:**
- Consumes: Task 1's `closePerson`, `canClosePerson`, `canRemove`, `removalNeedsAsking`, `isStarting`; Task 2's `SetupFlowView` and `PlateDisc`.
- Produces: `struct PersonDetails: View { init(model: SetupModel, id: DraftPerson.ID) }`.

The spec's "One person's details" and "Allergies" say what is on it and in which order. Beyond them:
- On an iPhone the table has their plate in the middle (84, name below), bolognese at 352, 128, size 160, and porridge at 18, 160, size 116, on a width of 393. On a card the family stays, as decoration.
- "This is me" goes through `setMe`. Choosing an age that is already chosen changes nothing.
- Names: `FieldCard("Name or nickname", label: "Name")`, content type `.givenName`, no autocorrection, return key "Done", which only puts the keyboard away. Also `FieldCard("Won't eat, e.g. mushrooms", label: "Won't eat")`.
- The allergy sentence is `calloutText` in `Palette.mute`, straight under the chips.
- An allergy chip is spoken as "Nuts allergy", with the selected trait when on, and no value.
- "Remove" asks with a system confirmation dialog titled "Remove Leo?" (or "Remove this person?"), with "Remove" (destructive) and "Cancel".
- Adding someone opens their details with nothing filled in. Closing the keyboard, "Done" and "Remove" put focus nowhere.

- [ ] **Step 1: Write the failing hosted test** `aNameBeingTypedSurvivesTheWindowChangingShape`: as `TableScreenTests` does, type "Sam" in the first field at 400 wide, then 800 x 700, 700 x 900 and 400: the field still says "Sam", the same person is open, and the draft has the name.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement. Step 4: Run.** PASS.
- [ ] **Step 5: UI tests:**
  - `testStartingWithYourself` (`-signedIn setup`, no draft): the heading and "Start with yourself" show, "Done" is off, no Remove; typing three spaces leaves it off; "Sam" turns it on; Done shows Sam's place, "You".
  - `testAddingAPerson`: add Leo, Age 4 to 6 (then "This is me" is gone), Nuts, Done: his place says so. Open him again: everything is as it was. Remove asks; Cancel keeps him; Remove takes him away.
  - `testRemovingSomeoneWithNoNameButAnAllergyAsks`.
  - `testPersonDetailsAtTheLargestTextSize` (dark, AX5) with the keyboard up: the name field stays above it, and Done and Remove are reachable.
  - Pictures of each.
- [ ] **Step 6: Run** them on the iPhone, look at each picture beside the spec's, then every unit test.
- [ ] **Step 7: Commit**: "Setup: one person's details"

---

### Task 4: Meals, lunch, snacks, supermarket and budget

**Files:**
- Create in `ios/MealPlanner/Features/Setup/`: `MealsStep.swift`, `LunchStep.swift`, `SnacksStep.swift`, `ShopStep.swift`, `BudgetStep.swift`
- Modify: `SetupFlowView.swift`, `SetupTable.swift`, `ios/MealPlanner/Design/Components/NumberStepper.swift`, `PersonChip.swift`
- Test: `ios/MealPlannerTests/NumberStepperTests.swift`, `ios/MealPlannerUITests/SetupFlowTests.swift`

**Interfaces:**
- Consumes: Task 2's table and layout.
- Produces: `NumberStepper(value:range:step:label:spokenLabel:person:style:format:)`. `spokenLabel` is what VoiceOver says, `label` if nil. `person: FamilyPerson?` puts their initial (38) before the label. `style: .row` is as now; `.large` has no visible label, buttons of 56 at either side, and the figure in Rubik 76 semibold relative to `.largeTitle`, above the buttons when they do not fit side by side. Its buttons are never under 44.

What is on the table, on an iPhone (centre x, centre y, size; 393 wide, y from the top of the screen):

| Step | Table |
|---|---|
| Meals | porridge "Breakfast" 102, 186, 142; sandwich "Lunch" 291, 186, 142; traybake "Dinner" 196.5, 424, 206. Chosen: a ring 5 wide in `brand` and a tick on it. Others at half strength, with their names at full strength |
| Lunch | everyone, plates 92 (68 on a short screen), round the sandwich, 132. Out: `PlateDisc(isEmpty:)` and the label "Out". No allergy labels |
| Snacks | bolognese 14, 196, 176; sandwich 204, 226, 172; porridge 378, 190, 142 |
| Supermarket | traybake 86, 214, 236; porridge 322, 170, 150 |
| Budget | up to four, plates 66 and no labels, round the traybake, 168. From five, only the traybake |

On a card the family is round the table on every step but Meals, and can be tapped only on Family and Lunch. As a list, Meals and Lunch are `ChoiceChip`s on the sheet.

VoiceOver: a meal is "Dinner", selected or not. A place at lunch is "Leo", with the value "Out at lunchtime" and selected when out. A snack row is "Snacks a day for Leo". The budget is "Weekly food budget", "£60".

- [ ] **Step 1: Write failing tests**: `NumberStepper` stays in its range at both ends in steps of 5, and at the smallest text size its buttons are still 44.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement. Step 4: Run.** PASS.
- [ ] **Step 5: UI test** `testTheMiddleSteps` (`four`): Dinner starts chosen, choose Lunch too; Leo out; Leo's snacks to 2 and never past 3, Mia's to 0; "Next" is off until Aldi is chosen; the budget starts at the suggestion in its own sentence, plus one tap is £5 more; Back through every step finds each answer kept. Pictures of all five, light. Then the same steps at AX5 in dark, each "Next" reachable and no figure cut off.
- [ ] **Step 6: Run** on the iPhone, look at each picture beside the spec's, then every unit test.
- [ ] **Step 7: Commit**: "Setup: meals, lunch, snacks, supermarket and budget"

---

### Task 5: The allergy check, and saving

**Files:**
- Create: `ios/MealPlanner/Features/Setup/AllergyCheckStep.swift`
- Modify: `SetupFlowView.swift`, `SetupTable.swift`
- Test: `ios/MealPlannerUITests/SetupFlowTests.swift`, `SetupNoticeTests.swift`

**Interfaces:**
- Consumes: `allergySummary(_:)`, `SetupModel.finish()`, Task 1's offline arguments.

The table, on an iPhone: bolognese 70, 172, 160; porridge 236, 148, 112; sandwich 356, 200, 130. On a card, the family with their allergy labels, as decoration.

The sheet: the title; "We plan around these. Always check packaging too. We can't check for any other allergy yet."; one card with a row for each person (initial 38, name, then their allergies in red with the warning sign, or "No allergies", and a small arrow); the switch "I've checked everyone's allergies", in `brand`; the error; "Plan my week". Allergies go under the name when they do not fit beside it. A row is a button, "Leo, allergies: nuts". While saving, the button shows progress as "Saving" and nothing else responds. Once saved but not read back, only "Plan my week" responds. `Haptics.success()` when `finish()` returns true.

- [ ] **Step 1: Write the UI tests:**
  - `testSetUpAFamilyLight`: from "Start a new household" (`-signedIn none`), with nothing filled in: Sam (me), Alex, Leo (Age 4 to 6, nuts), Mia (Toddler, dairy and egg), dinner, Leo out, snacks as they are, Aldi, the suggested budget, the check. "Plan my week" is off until the switch is on. Leo's row opens Leo; add Sesame; Done is back on the check, "Nuts, Sesame", and the switch is off. Switch on, "Plan my week" lands on Ready, with no notice. Pictures of every screen.
  - `testAllergyCheckDark` and `testAllergyCheckAtTheLargestTextSize` (AX5, `nine`): Noah's "Gluten, Sesame" is wholly on screen when scrolled to, and the switch and button are reachable.
  - `testAFailedSaveIsSaidAndTriedAgain` (`setupfails`, `four`): the offline message shows above the button, answers and switch are kept, a second tap lands on Ready.
  - In `SetupNoticeTests`: `testTheFamilyWasAlreadySetUp` (`setupexists`, `four`): after "Plan my week" the notice is over Ready.
- [ ] **Step 2: Run** `testSetUpAFamilyLight`. FAIL. **Step 3: Implement. Step 4: Run** all of them. PASS. Look at each picture beside the spec's.
- [ ] **Step 5: Run** every unit test and all of `HouseholdTests`.
- [ ] **Step 6: Commit**: "Setup: the allergy check, and saving"

---

### Task 6: Every screen, every size

**Files:**
- Modify: whatever the runs show to be wrong; `ios/README.md` (the new launch arguments, in a line)
- Create: `docs/superpowers/plans/2026-12-23-family-setup-handoff.md`

- [ ] **Step 1: The smallest iPhone.** Make a temporary iPhone SE (3rd generation) simulator, run all of `SetupFlowTests` and `SetupNoticeTests`, look at every picture, delete that simulator.
- [ ] **Step 2: The iPad**, upright and on its side: the same tests. Also turn it part way through typing a name.
- [ ] **Step 3: Reduce Motion** on the iPhone: walk through the steps and check that plates fade.
- [ ] **Step 4: VoiceOver's view.** Read the accessibility tree of every step on the iPhone and of Family and the check on the iPad: every control is there once, in reading order, with the words above, and nothing decorative is.
- [ ] **Step 5: Release build.** It builds, with no warnings, and none of the offline arguments is in it.
- [ ] **Step 6: Run** the whole scheme once on the iPhone. Expected: PASS.
- [ ] **Step 7: Write the handoff:** what a parent now sees, every visible decision made while building, what was left, how it was tested, what to try, and what Task 9 of Plan 3 must do (the Family tab behind the notice, and allergies in `members()`).
- [ ] **Step 8: Commit**: "Setup: checked at every size"
