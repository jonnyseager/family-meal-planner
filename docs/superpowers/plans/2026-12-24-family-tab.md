# Tabs, Family Page, Invites and Leaving Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** After setup a parent lands on the app's four tabs, sees their family and every allergy, can invite another adult, and can always sign out, leave or go back.

**Architecture:** `RootView` shows `MainTabView` when the phase is ready. The Family page reuses setup's table: `FamilyTable`, `Seating`, `SetupRoom` and `SetupLayout` place the people, with a list when they don't fit. `FamilyModel` reads the people and decides the one note to show. `AppModel` is the only place that leaves a household or signs out. One small server function lets the app show the invite that works now without making a new one.

**Tech Stack:** Swift 6, SwiftUI, iOS 26 SDK, XcodeGen, Swift Testing, XCUITest, Postgres (Supabase).

**Spec:** `docs/superpowers/specs/2026-12-24-family-tab-design.md`, with its pictures. It replaces Task 9 in `2026-12-20-plan-3-ios-foundation.md`.

## Global Constraints

- iOS 26 minimum. iPhone and iPad, one universal target. iPhone is portrait only.
- No dependencies other than `supabase-swift`. No new pictures.
- Never build or test against the live database. UI tests use the offline launch arguments only. No subagent makes a Supabase call: the controller applies the migration to `ios-dev`. Production waits for Jonny's "proceed".
- Colours, radii and spacing come only from the generated `Tokens.swift`, which does not change. SF Pro with Dynamic Type for text, Rubik for headings, names and figures only.
- Words straight on the cloth use `Palette.ink`. Red never goes straight on the cloth.
- Liquid Glass for the tab bar, sidebar and menu only, as the system draws it. Never glass on glass.
- Motion respects Reduce Motion. Everything you tap is at least 44 points. Nothing rests on colour alone. Dishes are hidden from VoiceOver.
- No name, allergy or error is ever cut off or made smaller. Everything can be scrolled clear of the tab bar.
- "No allergies" is said only when the allergies were read and there are none.
- Copy is exactly the spec's. UK English, no em dashes, in copy, comments and commits.
- Nothing new is stored on the phone. No allergy, name or invite code is logged.
- The welcome screens and setup keep their look and their tests, but for what the spec changes.
- No model identifiers in repo files. Commits go to `claude/charming-ride-n7dety` only.
- The Mac has 8 GB of memory: one build or simulator run at a time. The iPad Pro 11-inch simulator is signed in as Jonny: never uninstall the app there or erase it.

**Test commands** are in the implementer rules (`t.sh`). UNIT means `-only-testing:MealPlannerTests/<Suite>`, UI means `-only-testing:MealPlannerUITests/<Class>/<test>`.

## Review Focus

1. **The invite page is opened a second time.** The code already sent must still work, and is the one shown. Nothing but "Make a code" or "Make a new code" makes one. (Task 3.)
2. **Someone has an allergy this version doesn't know**, saved by a newer version on another phone. Never "No allergies", and never only the ones it knows. (Tasks 1 and 2.)
3. **A slow read of the household lands after leaving or signing out.** It must not bring the old family back. (Task 1.)
4. **Nine people with several allergies each, on the smallest iPhone.** Every allergy is named, nothing overlaps, and "Invite another adult" scrolls clear of the tab bar. (Tasks 2 and 5.)
5. **"Leave and delete" when the number of adults couldn't be read, or has changed.** The words never promise that others keep the plan unless there were others a moment ago. (Task 3.)

---

### Task 1: The rules and the server

**Files:**
- Create: `supabase/migrations/20261224000100_current_invite.sql`
- Modify: `supabase/tests/rls_test.sql`
- Modify: `ios/MealPlanner/Services/HouseholdService.swift`, `ios/MealPlanner/App/AppModel.swift`, `ios/MealPlanner/Features/Setup/SetupModel.swift`
- Modify: `ios/MealPlanner/Debug/OfflineHouseholds.swift`, `ios/MealPlanner/Debug/OfflineAuth.swift`
- Test: `ios/MealPlannerTests/HouseholdServiceTests.swift`, `AppModelTests.swift`, `SetupModelTests.swift`

**Interfaces:**
- Produces, in `HouseholdService.swift`:
  - `MemberSummary` gains `let allergies: [Allergen]?` (in `Allergen.allCases` order; nil when any saved one is not an `Allergen`) and `let isVegetarian: Bool`.
  - `struct Invite: Equatable, Sendable { let code: String; let expiresAt: Date }`
  - `HouseholdServicing`: `func currentInvite() async throws -> Invite?`, `func makeInvite() async throws -> Invite` (replaces `invite()`), `func adultCount() async throws -> Int`.
- Produces, in `AppModel`:
  - `var myMemberID: UUID? { get }`
  - `func leaveHousehold() async throws`: on success the phase is `.needsHousehold`, the setup draft and any notice are gone, and a refresh begun before it changes nothing. On failure nothing changes.
  - `func signOutByChoice() async throws`: as a sign-out, but owes no notice, whichever comes first of its return and the session change.
- Produces, offline: `-signedIn family` is a household of four, linked to nobody: Sam (adult), Alex (adult, vegetarian), Leo (4 to 6, nuts), Mia (toddler, dairy). `familyme` is the same, linked to Sam, with no invite and one adult. `familytwo` as `familyme`, with invite K7M2PQ and two adults. `familynine` is setup's nine, but at least one person has three allergies and one has all seven. `familynew` has one person with an allergy this version doesn't know. `familyfails` can't read the people the first time. `familylong` has the adult "Christopherson". `OfflineAuth.signOut()` ends the session. Existing scenarios keep what they have.

- [ ] **Step 1: The migration.** `current_invite()` returns a table of `code text, expires_at timestamptz`, `language sql stable security definer set search_path = public`: the unused invite of `my_household()` with `expires_at > now()`, at most one, the latest to expire. Revoke from `public, anon`; grant execute to `authenticated`. No table changes.
- [ ] **Step 2: Its checks**, in `rls_test.sql`, beside the invite checks there: the maker reads back the code `create_invite` returned; the other adult in the household reads the same one; reading twice returns the same code and leaves one live invite; an expired one and a used one return no row; someone in another household gets no row. Do not run it: the controller does, on `ios-dev`.
- [ ] **Step 3: Failing unit tests for decoding.** `allergiesAreReadInOrder` (`["nuts","dairy"]` gives `[.dairy, .nuts]`), `noAllergiesIsAnEmptyList`, `anUnknownAllergyMakesThemAllUnread` (`["nuts","mustard"]` gives nil), `vegetarianIsRead`, `makingAnInviteReadsItsDate`.
- [ ] **Step 4: Implement** the service. `members()` selects `id, name, age, position, allergies, diet`. `adultCount()` counts the rows of `household_users` that row-level security shows. PASS.
- [ ] **Step 5: Failing unit tests for `AppModel`.** `leavingGoesBackToTheStart`, `leavingClearsTheAnswersAndOwesNoNotice`, `aFailedLeaveChangesNothing`, `aReadBegunBeforeLeavingIsIgnored`, `signingOutByChoiceOwesNoNotice` (both orders), `aFailedSignOutStaysSignedInAndCanStillOweANotice` (a later sign-out by itself owes one).
- [ ] **Step 6: Implement.** PASS.
- [ ] **Step 7: Failing unit tests for `SetupModel`.** `meComesBackWithAnAdultAge` (adult, child, adult: still me), `meStaysOffWhenTurnedOffByHand`, `meStaysWithWhoeverWasChosenSince`, `anUnexpectedFailureReadsTheHouseholdAgain`, `aSignedOutFailureLeavesSetup`, `anOfflineFailureDoesNotReadAgain`.
- [ ] **Step 8: Implement.** Who was me is remembered in the model only, not in the draft. PASS.
- [ ] **Step 9: Run the unit tests in full.** PASS. **Commit:** "Family tab: what it reads, leaving and signing out".

### Task 2: The tabs and the Family page

**Files:**
- Create: `ios/MealPlanner/Features/Shell/MainTabView.swift` (with `enum AppTab: CaseIterable { case week, shop, family, recipes }`), `ios/MealPlanner/Features/Shell/ComingLaterView.swift`
- Create: `ios/MealPlanner/Features/Family/FamilyModel.swift`, `FamilyView.swift`, `FamilyPlace.swift`, `FamilyNote.swift`
- Modify: `ios/MealPlanner/App/RootView.swift`; `ios/MealPlanner/Features/Setup/SetupPlace.swift`, `SetupLayout.swift` only as far as sharing them needs
- Test: `ios/MealPlannerTests/FamilyModelTests.swift`, `FamilyPlaceTests.swift`, `MainTabTests.swift`; `ios/MealPlannerUITests/FamilyTests.swift`

**Interfaces:**
- Consumes: Task 1's `MemberSummary`, `AppModel.myMemberID`, offline scenarios. Setup's `FamilyTable`, `Seating`, `SetupRoom`, `SetupLayout`, `PlateDisc`, `PersonChip`, `ReadingOrder`.
- Produces: `FamilyModel(app:)`, `@Observable @MainActor`, with `enum State: Equatable { case loading, failed(String), loaded([MemberSummary]) }`, `private(set) var state`, `var note: Note?`, `enum Note: Equatable { case allergiesNotRead, notChecked, whichIsYou }`, `func load() async`. A second `load()` while one runs joins it or is ignored; a failed one after a good one keeps the people.
- Produces: `FamilyView(app:)`. The menu button, "Invite another adult" and the note's "Choose" are drawn here. What they open comes in Task 3, so until then tapping them does nothing.
- Produces: `func allergyLabel(_ allergies: [Allergen]?) -> String`: "Gluten, dairy, egg", "No allergies" or "Allergies not read"; `func aboutLine(_ member: MemberSummary, isMe: Bool) -> String`: "You, teen or adult", "Teen or adult, vegetarian".

- [ ] **Step 1: Failing unit tests.** `allergyLabel`: none, one, three, all seven, nil. `aboutLine`: the four cases of me and vegetarian, and a child. `FamilyModel.note`: each alone; all three at once gives `allergiesNotRead`; linked to nobody but no adult in the family gives nil; each goes when what it is about does. `load`: failure then success; success then failure keeps the people and notes `notChecked`; a failure that means signed out signs out (`app.refresh()`).
- [ ] **Step 2: Implement** the model and the two functions. PASS.
- [ ] **Step 3: Failing tests for the tabs.** `opensOnWeek`, `opensOnFamilyWithSomethingToSay`, `movesToFamilyWhenThereIsSomethingToSay`. UI: `testTheFourTabs`: each tab's heading and line, word for word.
- [ ] **Step 4: Implement** `MainTabView` with `TabView(selection:)`, `.tabViewStyle(.sidebarAdaptable)` and the sidebar as the iPad's default placement, and `ComingLaterView(title:dish:heading:line:)`. `RootView` shows it for `.ready`. PASS.
- [ ] **Step 5: Failing UI tests for the page.** With `familyme`: every name, about line and label exists, and VoiceOver's label for Leo is "Leo, age 4 to 6, allergies: nuts". With `familynew`: "Allergies not read", the note, and nowhere "No allergies" for that person. With `familyfails`: "We couldn't read your family", then "Try again" shows the people. With `familylong`, and at the largest text size: the list. With `familynine`: every allergy named, no two places overlap, and "Invite another adult" can be scrolled clear of the tab bar. With `family`: "Which of these is you?".
- [ ] **Step 6: Implement** the page. It is setup's family step with no "Add a person": the same seats, plate sizes and rule for when to use the list. On a card the sheet is always under the table. PASS, and look at every picture beside the design's.
- [ ] **Step 7: Run the unit tests in full and setup's UI tests.** PASS. **Commit:** "Family tab: the tabs and the family round the table".

### Task 3: Inviting, signing out, leaving, and who you are

**Files:**
- Create: `ios/MealPlanner/Features/Family/InviteModel.swift`, `InviteSheet.swift`, `FamilyMenu.swift`, `ChooseMeSheet.swift`
- Modify: `ios/MealPlanner/Features/Family/FamilyView.swift`; `ios/MealPlanner/Features/Household/WhichIsYouModel.swift` if shared
- Test: `ios/MealPlannerTests/InviteModelTests.swift`, `LeavingTests.swift`; `ios/MealPlannerUITests/FamilyTests.swift`

**Interfaces:**
- Consumes: `currentInvite()`, `makeInvite()`, `adultCount()`, `leaveHousehold()`, `signOutByChoice()`, `linkMe(to:)`, `FamilyModel.load()`.
- Produces: `func inviteMessage(_ invite: Invite) -> String`, the spec's words, the link last with nothing after it; `func lastDay(of invite: Invite) -> String`, "Thursday 31 December"; `enum LeaveWarning { case onlyAdult, othersStay, unknown }` with the spec's words for each.

- [ ] **Step 1: Failing unit tests.** `inviteMessage` for K7M2PQ is the spec's word for word, has no em dash, and `InviteCode.amongWords(_:)` finds K7M2PQ in it, and finds "ABCDEF" when that is the code. `openingReadsAndNeverMakes` (counts calls), `openingAgainShowsTheSameCode`, `makingANewOneReplacesIt`, `aFailedReadCanBeTriedAgain`, `aFailedNewCodeKeepsTheOldOne` and says why, `twoTapsMakeOneCode`. `LeaveWarning`: 1, 2 and a failed read.
- [ ] **Step 2: Implement** the models. PASS.
- [ ] **Step 3: Failing UI tests.** With `familyme`: open the sheet, "Make a code", the code, its day and "Send invite"; close and open: the same code and no "Make a code". Menu, "Sign out", "Cancel" stays, "Sign out" goes to sign-in with no notice. Menu, "Leave household" shows the only adult's words and "Leave and delete" goes to "Set up your household". With `familytwo`: the other words. With `family`: "Choose", tap Sam: the note goes, and Sam is "You, teen or adult".
- [ ] **Step 4: Implement** the sheets, the menu and the alerts. "Copied" shows for two seconds and is announced. PASS, and look at every picture beside the design's.
- [ ] **Step 5: Run the unit tests in full.** PASS. **Commit:** "Family tab: invites, signing out, leaving and who you are".

### Task 4: The way out of setup

**Files:**
- Modify: `ios/MealPlanner/Features/Setup/SetupFlowView.swift`, `SetupModel.swift`, `PersonDetails.swift` as needed; `ios/MealPlanner/Features/Household/CreateOrJoinView.swift`, `CreateOrJoinModel.swift`
- Test: `ios/MealPlannerTests/SetupModelTests.swift`, `ios/MealPlannerUITests/SetupFlowTests.swift`, `HouseholdTests.swift`

**Interfaces:**
- Consumes: `leaveHousehold()`, `signOutByChoice()`.
- Produces: `SetupModel.canLeave: Bool` (the family step with nobody open, or the first screen of all; never while locked), `func leaveSetup() async`, `private(set) var leaveError: String?`.

- [ ] **Step 1: Failing unit tests.** `canLeave` on the first screen, on the family step, not on someone's details opened later, not on later steps, not while saving. `leavingClearsTheDraft`. `aFailedLeaveKeepsEveryAnswer` and sets `leaveError`.
- [ ] **Step 2: Implement** the model. PASS.
- [ ] **Step 3: Failing UI tests.** On the first screen: "Back", the question word for word, "Keep going" keeps a typed name, "Clear and go back" shows "Set up your household", and starting again begins with nobody. On the family step: the same. Someone opened later has no "Back". "Set up your household" has "Sign out", which goes to sign-in.
- [ ] **Step 4: Implement** both screens, on a sheet and on a card, and at the largest text. PASS, and look at every picture beside the design's.
- [ ] **Step 5: Run setup's and the household's UI tests in full.** PASS. **Commit:** "Setup: a way back out".

### Task 5: Every size, and two tests that need a control

**Files:**
- Modify: `ios/MealPlannerUITests/FamilyTests.swift`, `SetupFlowTests.swift`, `ScreenHelpers.swift`; `ios/MealPlannerTests/SetupFlowViewTests.swift`; `ios/README.md`
- Modify: whatever the checks below find

- [ ] **Step 1: Controls for the double-tap tests.** `touchTwice` on a chip of an open person, after the pause, leaves it as it began, once one touch has been shown to change it: so both touches are known to count. In `theWaitStartsAgainAndAlwaysEnds`, show that the screen really leaves and comes back.
- [ ] **Step 2: Pictures and checks** of the tabs, the Family page (four, nine, list), the invite sheet, the alerts and the way out of setup: light, dark, largest text, the smallest iPhone, an iPad upright and on its side, and a window 500 points wide. Fix what is cut off, covered or out of line.
- [ ] **Step 3: VoiceOver and Reduce Motion.** Reading order on the page: title, menu, note, people in family order, then the sheet. Nothing slides with Reduce Motion on.
- [ ] **Step 4: `ios/README.md`:** the new offline scenarios. **Step 5: Run every test on the iPhone.** PASS. **Commit:** "Family tab: checked at every size".

### After the tasks (the controller)

- [ ] Before Task 3 ends: apply `20261224000100_current_invite.sql` to `ios-dev` only, and run `rls_test.sql` there.
- [ ] Two adults, for real, on `ios-dev`: one starts a household, sets up a family with a nut allergy, makes a code and sends it; the other opens the link on the iPad, joins, says who they are and lands on the tabs with the sidebar. The first opens the invite page again. Someone else goes back out of setup and signs out.
- [ ] The final review, as subagent-driven development sets out.
- [ ] Production: `20261220000100_finish_setup.sql` and `20261224000100_current_invite.sql` wait for Jonny's "proceed" (Plan 3, Task 10).
