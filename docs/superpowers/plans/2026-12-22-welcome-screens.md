# Welcome Screens (The Family Table) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The sign-in and joining screens sit on a linen table with four real dishes, as in the approved mockups, and work exactly as they do now.

**Architecture:** One backdrop (cloth and dishes) lives in `RootView` behind every welcome screen, so the dishes can slide as screens change. Each screen says which arrangement it wants; a pure function turns that into plate positions for any screen size. The controls sit in one shared container that is a bottom sheet on a narrow screen and a centred card on a wide one. The six code boxes are a drawing over one ordinary text field.

**Tech Stack:** Swift 6, SwiftUI, iOS 26 SDK, XcodeGen, Swift Testing, XCUITest, Deno (tokens), Python with numpy and Pillow (pictures, run once on the Mac).

**Spec:** `docs/superpowers/specs/2026-12-22-welcome-screens-design.md`. Mockups: https://claude.ai/artifact/TZsvQ8rn4r3NkdxWXQyHFp, page "Family table (chosen)".

**Starts after:** Plan 3 Task 7 is reviewed and pushed. Plan 3 Task 8 (family setup) waits for its own design.

## Global Constraints

- iOS 26 minimum. iPhone and iPad, one universal target. iPhone is portrait only.
- No dependencies other than `supabase-swift`.
- Never build or test against the live database. UI tests use the offline launch arguments (`-signedOut`, `-signedIn ...`).
- No change to how sign-in or joining works. The email code is still checked as soon as it is complete. Join still waits for a tap.
- Colours and radii come only from the generated `Tokens.swift`. No hex values in Swift outside that file. No existing value in `design/tokens.json` changes.
- SF Pro with Dynamic Type for text. Rubik for headings and figures only.
- Motion respects Reduce Motion (`Motion.spring(_:)`).
- UK English, no em dashes. The only new wording is "Check your email" and "Ask them for the 6-character code from their Family tab."
- The cloth and dishes are hidden from VoiceOver. Everything you tap is at least 44 points.
- All the pictures together: 2 MB at most.
- No model identifiers in repo files. Commits go to `claude/charming-ride-n7dety` only.
- The Mac has 8 GB of memory: one build or simulator run at a time. A test that fails now and then is reported after three runs, not chased.
- The iPad Pro 11-inch simulator is signed in as Jonny: never uninstall the app there, erase it or shut it down.

**Test commands**, run from `ios/`:

- UNIT: `xcodegen && xcodebuild test -scheme MealPlanner -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:MealPlannerTests/<Suite>`
- UI: the same with `-only-testing:MealPlannerUITests/<Class>`
- TOKENS, from the repo root: `deno test --allow-read design/ && deno run --allow-read design/check-contrast.ts`

## Review Focus

1. **Three or more adults, or a long name.** A name would land on top of a dish and be unreadable. Any dish that would sit under words on the cloth is left out. (Tasks 2 and 6.)
2. **Typing one character too many, or a space, then Delete.** Hidden extras would make Delete seem to do nothing. One press always removes the last character you can see. (Task 3.)
3. **Pasting more than the code**: "Your code is 123 456", or a whole `mealplanner://join/K7M2PQ` link. The boxes show just the code. (Task 3.)
4. **An error appears while the keyboard is up** on the smallest iPhone. It is visible above the keyboard without scrolling. (Tasks 4, 5 and 7.)
5. **The window changes shape while someone is typing** (iPad rotated or resized, iPhone Duo opened), and sheet becomes card. What was typed stays, and so does the screen they were on. (Task 2.)

---

### Task 1: Pictures and tokens

**Files:**
- Create: `design/welcome/build-pictures.py` (copy of `.superpowers/sdd/2026-12-20-plan-3-ios-foundation/welcome-design/build-pictures.py`, already run and checked)
- Create in `ios/MealPlanner/Resources/Assets.xcassets/`: `Cloth.imageset` (light, and dark as its Dark Appearance), `traybake.imageset`, `bolognese.imageset`, `sandwich.imageset`, `porridge.imageset`, each one universal HEIC
- Modify: `design/tokens.json`, `ios/MealPlanner/Design/Tokens.swift` (generated)
- Test: `design/check-contrast_test.ts`, `ios/MealPlannerTests/PicturesTests.swift`

**Interfaces:**
- Produces: `Image("Cloth")` and `Image("<dish>")`, each dish a square photo whose edges touch the plate's rim, so a circle clips it exactly. `Palette.plateRing`, `Palette.shadow`, `Radius.sheet`, `Radius.panel`, `Radius.codeBox`.

- [ ] **Step 1: Write the failing tests**

```ts
Deno.test("errors on the plain background are checked", async () => {
  const t = JSON.parse(await Deno.readTextFile(new URL("./tokens.json", import.meta.url)));
  assert(t.pairs.some((p: { fg: string; bg: string; use: string }) =>
    p.fg === "danger" && p.bg === "background" && p.use === "text"));
});
```

```swift
struct PicturesTests {
    @Test(arguments: ["traybake", "bolognese", "sandwich", "porridge"])
    func dishIsASquare(name: String) throws {
        let image = try #require(UIImage(named: name))
        #expect(image.size.width == image.size.height)
    }

    @Test func clothHasALightAndADarkVersion() throws {
        let images = try [UIUserInterfaceStyle.light, .dark].map {
            try #require(UIImage(named: "Cloth", in: nil, compatibleWith: UITraitCollection(userInterfaceStyle: $0)))
        }
        #expect(images[0].pngData() != images[1].pngData())
    }
}
```

- [ ] **Step 2: Run** TOKENS and UNIT `PicturesTests`. Expected: both FAIL (pair missing, images missing).
- [ ] **Step 3: Add to `design/tokens.json`**, then run `deno run --allow-read --allow-write design/gen-swift-tokens.ts`:
  - colours `plateRing` (light `#FFFFFF`, dark `#F1ECE3`) and `shadow` (light `#3A2C1E`, dark `#000000`)
  - radii `sheet` 28, `panel` 32, `codeBox` 14
  - pair `danger` on `background`, use `text`
- [ ] **Step 4: Build the pictures** and put them in the catalogue:

```bash
python3 design/welcome/build-pictures.py "$HOME"/Library/CloudStorage/GoogleDrive-*/"My Drive/Meal Planner/Photos/Style-round" "$TMPDIR/welcome-pictures"
```

Expected: a total near 1,397,000 bytes, contrast near 4.91 (light) and 8.62 (dark), exit 0. The script stops with an error above 2,000,000 bytes or below 4.8. Use the Python that has numpy (`/Library/Frameworks/Python.framework/Versions/3.14/bin/python3`). The photos are only read, never moved.

- [ ] **Step 5: Run** TOKENS and UNIT `PicturesTests` and `DesignTests`. Expected: PASS, with danger on background at 5.7 light and 8.0 dark.
- [ ] **Step 6: Check what ships.** Compare the size of `Assets.car` in the built app before and after. Expected: it grows by no more than 2,000,000 bytes. If Xcode has re-encoded the pictures larger, turn off its compression for them.
- [ ] **Step 7: Commit**: "Welcome: cloth and dish pictures"

---

### Task 2: The table, and the sheet or card on it

First used by the loading and "Try again" screens.

**Files:**
- Create: `ios/MealPlanner/Design/Table/TableLayout.swift` (positions, no SwiftUI views), `Table.swift` (shared state and modifiers), `TableBackdrop.swift`, `TableScreen.swift`
- Modify: `ios/MealPlanner/App/RootView.swift`, `ios/MealPlanner/App/LoadingView.swift`, `ios/MealPlanner/Design/Components/ErrorNote.swift`, `ios/MealPlannerUITests/ScreenHelpers.swift`, `ios/MealPlannerUITests/HouseholdTests.swift`
- Test: `ios/MealPlannerTests/TableLayoutTests.swift`, `ios/MealPlannerTests/TableScreenTests.swift`

**Interfaces:**
- Consumes: Task 1's images and tokens.
- Produces:

```swift
enum Dish: String, CaseIterable { case traybake, bolognese, sandwich, porridge }
struct Plate: Equatable { let dish: Dish; let centre: CGPoint; let diameter: CGFloat }
/// `codeResting` is either code screen with the keyboard away.
enum TableScene { case loading, signIn, emailCode, join, codeResting, start, who }
enum TableLayout {
    static func isCard(width: CGFloat) -> Bool          // 600 points or wider
    static func plates(for scene: TableScene, in size: CGSize, clearOf words: CGRect?) -> [Plate]
}
@Observable @MainActor final class Table { var scene = TableScene.loading; var words: CGRect? }
extension View {
    func tableScene(_ scene: TableScene) -> some View   // sets the scene when shown and when it changes
    func wordsOnCloth() -> some View                    // reports its frame, and clears it when it goes
}
struct TableScreen<Content: View>: View {               // the sheet or card; scrolls to a new error
    init(error: String? = nil, @ViewBuilder content: () -> Content)
}
// UI tests
func waitForAppearance(_ appearance: XCUIDevice.Appearance, beside element: XCUIElement)
func assertAboveKeyboard(_ element: XCUIElement, in app: XCUIApplication)
```

**Plate positions** (centre x, centre y, diameter, drawn in this order), from the mockups:

| Scene | At 393 × 852 |
|---|---|
| signIn | sandwich 58, 52, 190; traybake 300, 146, 290; bolognese 52, 298, 250; porridge 262, 388, 170 |
| emailCode | traybake 78, 86, 280; porridge 322, 132, 212 |
| join | bolognese 70, 96, 270; sandwich 318, 118, 220 |
| codeResting | traybake 92, 150, 290; porridge 338, 66, 190; bolognese 332, 322, 250; sandwich 96, 398, 190 |
| start | sandwich 4, 28, 150; traybake 252, 190, 400; bolognese 48, 506, 300; porridge 322, 506, 190 |
| who | traybake 146, 806, 460; sandwich 398, 592, 180 |
| loading | none |

When `isCard`, every scene except loading uses one arrangement, so nothing moves behind the card:

| Window | Positions |
|---|---|
| Wider than tall, at 1210 × 834 | traybake 110, 140, 430; bolognese 1120, 190, 400; porridge 1016, 722, 290; sandwich 176, 700, 350 |
| Taller than wide, at 834 × 1210 | traybake 150, 150, 430; bolognese 752, 206, 390; porridge 716, 1040, 280; sandwich 170, 1050, 360 |

For any other size, x scales with the width, y with the height, and the diameter with the smaller of the two. A plate whose circle touches `words` is left out.

- [ ] **Step 1: Write the failing layout tests**

```swift
struct TableLayoutTests {
    let phone = CGSize(width: 393, height: 852)

    @Test func signInMatchesTheMockup() {
        #expect(TableLayout.plates(for: .signIn, in: phone, clearOf: nil) == [
            Plate(dish: .sandwich, centre: CGPoint(x: 58, y: 52), diameter: 190),
            Plate(dish: .traybake, centre: CGPoint(x: 300, y: 146), diameter: 290),
            Plate(dish: .bolognese, centre: CGPoint(x: 52, y: 298), diameter: 250),
            Plate(dish: .porridge, centre: CGPoint(x: 262, y: 388), diameter: 170),
        ])
    }

    @Test func dishesShrinkOnAShortPhone() throws {
        let traybake = try #require(TableLayout.plates(for: .signIn, in: CGSize(width: 375, height: 667), clearOf: nil)
            .first { $0.dish == .traybake })
        #expect(abs(traybake.diameter - 290 * 667 / 852) < 0.01)
        #expect(abs(traybake.centre.x - 300 * 375 / 393) < 0.01)
    }

    @Test func nothingIsOnTheTableWhileLoading() {
        #expect(TableLayout.plates(for: .loading, in: phone, clearOf: nil).isEmpty)
        #expect(TableLayout.plates(for: .loading, in: CGSize(width: 1210, height: 834), clearOf: nil).isEmpty)
    }

    @Test func aDishUnderWordsIsLeftOut() {
        let twoAdults = CGRect(x: 20, y: 92, width: 353, height: 376)
        #expect(TableLayout.plates(for: .who, in: phone, clearOf: twoAdults).map(\.dish) == [.traybake, .sandwich])
        let fourAdults = CGRect(x: 20, y: 92, width: 353, height: 600)
        #expect(TableLayout.plates(for: .who, in: phone, clearOf: fourAdults).isEmpty)
        // The corner of the frame round a plate is not the plate.
        let corner = CGRect(x: 0, y: 576, width: 2, height: 2)
        #expect(TableLayout.plates(for: .who, in: phone, clearOf: corner).count == 2)
    }

    @Test func aNarrowWindowUsesThePhoneLayout() {
        #expect(!TableLayout.isCard(width: 440))
        #expect(!TableLayout.isCard(width: 599))
        #expect(TableLayout.isCard(width: 600))
        #expect(TableLayout.isCard(width: 834))
    }

    @Test func aCardKeepsTheDishesStill() {
        let pad = CGSize(width: 1210, height: 834)
        let signIn = TableLayout.plates(for: .signIn, in: pad, clearOf: nil)
        #expect(signIn.count == 4)
        #expect(signIn == TableLayout.plates(for: .start, in: pad, clearOf: nil))
    }
}
```

- [ ] **Step 2: Write the failing resize test** (Review Focus 5). `TableScreenTests`: host a `TableScreen` whose content is a small view that counts its `onAppear` calls, in a `UIHostingController` in a window 800 points wide; lay out; change the width to 400; lay out again. Assert the count is 1.
- [ ] **Step 3: Run** UNIT for both. Expected: FAIL, types not found.
- [ ] **Step 4: Implement `TableLayout` and `Table`.**
- [ ] **Step 5: Implement `TableBackdrop(table: Table)`.** Ignores all safe areas and the keyboard. Hidden from accessibility and from touches.
  - Cloth: fills the screen, never drawn narrower than 1240 points, held at the top left. It stays still.
  - Dish: clipped to a circle. Shadow in `Palette.shadow`: light 0.34 opacity, radius 15, y 16; dark 0.62, 17, 18.
  - Behind the clock: a fade of `Palette.background` from 0.85 to 0 opacity, from the top edge to 16 points below the safe area, so the time and battery can be read over a dark plate.
  - Movement: dishes slide with `Motion.spring`. With Reduce Motion on, the old arrangement fades out and the new one fades in, and nothing travels. A dish that is new to the table fades in.
- [ ] **Step 6: Implement `TableScreen`.** One view tree for both shapes: changed values, not an `if` around the content, or the window changing shape would lose what was typed. Content is a leading column, `Space.l` apart, no wider than 375 (the Apple button's limit).

| | Sheet | Card |
|---|---|---|
| Where | Bottom, full width, background running under the home indicator | Centred, 460 wide |
| Corners | `Radius.sheet`, top only | `Radius.panel` |
| Padding | 24 top, 20 sides, 20 bottom, or 0 above a home indicator | 36 top, 32 bottom |
| Shadow in `Palette.shadow` | light 0.18, radius 15, y -10; dark 0.5, 17, -10 | 0.36, radius 30, y 24 |

  It is a `ScrollView` filling the space above the keyboard, so the sheet rests on the keyboard. The table shows for at least 24 points above the sheet (88 at accessibility sizes) before anything scrolls. Fill is `Palette.background`. When `error` becomes non-nil or changes, scroll the `ErrorNote` into view.
- [ ] **Step 7: Use it.** `RootView` owns one `Table`, puts it in the environment, and shows `TableBackdrop` behind the `loading`, `signedOut`, `needsHousehold` and `pickMe` phases only. `LoadingView`: a spinner in `Palette.ink` on the bare cloth with scene `.loading`; on failure, a `TableScreen` with scene `.signIn` and the same title, message and button as now.
- [ ] **Step 8: Change the UI test helpers.** `waitForAppearance` samples the pixel 6 points left of the element's middle, which is sheet, card or bare cloth, in place of the screen's left edge (now a dish). Pass each screen's heading. `assertAboveKeyboard` checks that the keyboard exists and that the element's frame lies between the top of the screen and the top of the keyboard. It must not use `isHittable`, and nor may `reveal` be used on an error: an `ErrorNote` never counts as hittable, even in plain view (found in Plan 3 Task 7). The gallery keeps its own check.
- [ ] **Step 9: Run** UNIT (all) and UI `HouseholdTests/testLoadFailedLight`, `testLoadFailedDark`, `testLoadFailedDarkAtLargestTextSize`. Expected: PASS. Look at the screenshots: message and button on the sheet, clock readable.
- [ ] **Step 10: Commit**: "Welcome: the table, and the sheet on it"

---

### Task 3: The six code boxes

**Files:**
- Create: `ios/MealPlanner/Design/Components/CodeField.swift`
- Modify: `ios/MealPlanner/Design/Typography.swift`, `ios/MealPlanner/Debug/ComponentGallery.swift`, `ios/MealPlanner/Design/Components/FieldCard.swift` (corner `Radius.card`, outline `Palette.track`, as in the mockups)
- Test: `ios/MealPlannerTests/CodeFieldTests.swift`, `ios/MealPlannerUITests/CodeFieldTests.swift`

**Interfaces:**
- Consumes: `InviteCode.fromURL(_:)`, `FieldCard`.
- Produces:

```swift
struct CodeField: View {
    enum Kind { case email, invite }
    init(_ kind: Kind, text: Binding<String>, label: String, isWrong: Bool, isFocused: FocusState<Bool>.Binding)
    /// What the boxes can show: at most six characters.
    static func clean(_ raw: String, for kind: Kind) -> String
}
extension Font { static let codeFigure: Font }   // Rubik 26 semibold, relative to .title
```

- [ ] **Step 1: Write the failing unit tests**

```swift
struct CodeFieldTests {
    @Test(arguments: [("123 456", "123456"), ("Your code is 123-456.", "123456"), ("1234567", "123456"),
                      ("12\u{200D}3", "123"), ("\u{0661}\u{0662}", ""), ("", "")])
    func emailCode(raw: String, want: String) {
        #expect(CodeField.clean(raw, for: .email) == want)
    }

    // O and 0 are never in a real code, but what someone types has to appear.
    @Test(arguments: [("k7m2pq", "K7M2PQ"), ("K7M-2PQ", "K7M2PQ"), ("o0o0o0", "O0O0O0"), ("K7M2PQR", "K7M2PQ"),
                      ("mealplanner://join/K7M2PQ", "K7M2PQ"), (" mealplanner://join/k7m2pq\n", "K7M2PQ")])
    func inviteCode(raw: String, want: String) {
        #expect(CodeField.clean(raw, for: .invite) == want)
    }
}
```

- [ ] **Step 2: Run** UNIT `CodeFieldTests`. Expected: FAIL, `CodeField` not found.
- [ ] **Step 3: Implement `CodeField`.**
  - One real `TextField` lies over the boxes, with clear text and no visible cursor, and fills their whole area. It carries the label and value for VoiceOver; the boxes are hidden from it. Callers add `.textContentType`, `.keyboardType`, `.submitLabel` and `.onSubmit` as they do to `FieldCard`.
  - When the text changes, write `clean` back if it differs, so the field never holds a character the boxes don't show. Keep the cursor at the end, but leave a selection alone (Select All, then Paste).
  - If SwiftUI's field drops characters under fast typing with this, wrap a `UITextField` that filters in `shouldChangeCharactersIn` instead, with the same interface.
  - Boxes: six equal, `Space.s` apart, at least 58 high and growing with the text, `Radius.codeBox`, fill `Palette.card`, characters in `codeFigure` and `Palette.ink`. Outline: 1 point `Palette.track`; the next empty box while typing, 2.5 `Palette.brand`; all six when wrong, 1.5 `Palette.danger`.
  - At accessibility text sizes, show a `FieldCard` with the same label and cleaning.
- [ ] **Step 4: Add to the gallery**, under a "Code" heading: an empty invite field labelled "Gallery code" and a wrong one, "K7M2PQ".
- [ ] **Step 5: Write the UI tests** on `-gallery`, one test each, reading the "Gallery code" field's value:
  - typing `k7m2` gives "K7M2"; one Delete gives "K7M"
  - typing `K7M2PQR` gives "K7M2PQ"; one Delete gives "K7M2P" (Review Focus 2)
  - typing `K7 ` gives "K7"; one Delete gives "K"
  - tapping the first box with "K7M" already typed, then typing `2`, gives "K7M2"
  - with `mealplanner://join/K7M2PQ` on the clipboard, a long press and Paste gives "K7M2PQ" (Review Focus 3)
- [ ] **Step 6: Run** UNIT `CodeFieldTests`, UI `CodeFieldTests` and `GalleryScreenshots`. Expected: PASS. Look at the "Code" part in light, dark and the largest text.
- [ ] **Step 7: Commit**: "Welcome: six boxes for a code"

---

### Task 4: Sign in and the email code

**Files:**
- Modify: `ios/MealPlanner/Features/SignIn/SignInView.swift`, `EmailCodeView.swift`, `SignInModel.swift`
- Test: `ios/MealPlannerTests/SignInModelTests.swift`, `ios/MealPlannerUITests/SignInTests.swift`

**Interfaces:**
- Consumes: `TableScreen`, `tableScene`, `CodeField(.email, ...)`, `assertAboveKeyboard`, `waitForAppearance(_:beside:)`.
- Produces: `SignInModel.isCodeWrong: Bool`, true while `error` is the "That code didn't work" message. Editing the code clears that message, and so the red outlines. Other errors, such as being offline, leave the boxes alone.

- [ ] **Step 1: Write the failing unit tests** in `SignInModelTests`, with that file's existing stub service:
  - after a refused code, `isCodeWrong` is true; setting `code = "12345"` makes it false and `error` nil
  - after an offline failure, `isCodeWrong` is false, and editing the code keeps the offline message
- [ ] **Step 2: Run** UNIT `SignInModelTests`. Expected: FAIL.
- [ ] **Step 3: Implement**, then run again. Expected: PASS.
- [ ] **Step 4: Change `SignInTests`:**
  - the code screen's heading is "Check your email"; "Meal Planner" and the small print belong to the first screen only, so captures of the code screen run from the new heading to "Use a different email"
  - replace "The pad moved Sign in" with: on iPhone at the default text size, `assertAboveKeyboard(signIn, in: app)` once the pad is up
  - after half an address is refused, tap Email again so the keyboard is certainly up, then `assertAboveKeyboard(wrong, in: app)` (Review Focus 4)
  - after the refused code, press Delete once in the field: the message goes
- [ ] **Step 5: Run** UI `SignInTests/testLight`. Expected: FAIL, "Check your email" not found.
- [ ] **Step 6: Restyle the views** to match "Sign in" and "Email code":
  - Sign in: `TableScreen(error:)` with scene `.signIn` and the same words and controls. The rule beside "or" uses `Palette.track`. The error moves to directly under the Email field, above the button, so it stays above the keyboard.
  - Email code: `ScreenTitle("Check your email")`, the existing sentence with the address on its own line, `CodeField`, the error directly under the boxes, Sign in, the notice, then the two links side by side, one above the other when they don't fit. Scene `.emailCode` while typing, `.codeResting` when not.
- [ ] **Step 7: Run** UI `SignInTests` and UNIT (all). Expected: PASS. Put the light and dark pictures beside the mockups.
- [ ] **Step 8: Commit**: "Welcome: sign in and email code on the table"

---

### Task 5: Start or join, and join with a code

**Files:**
- Modify: `ios/MealPlanner/Design/Components/PrimaryButton.swift`, `ios/MealPlanner/Features/Household/CreateOrJoinView.swift`, `JoinCodeView.swift`, `CreateOrJoinModel.swift`
- Test: `ios/MealPlannerTests/AppModelTests.swift` (where the joining tests are), `ios/MealPlannerUITests/HouseholdTests.swift`

**Interfaces:**
- Consumes: as Task 4, with `CodeField(.invite, ...)`.
- Produces: `PrimaryButton(..., isOutlined: Bool = false)`: clear fill, 1.5 point `Palette.brand` outline, `Palette.brand` words, same size and progress behaviour. `CreateOrJoinModel.isCodeWrong: Bool`, with the same rule as Task 4 for "That code doesn't work".

- [ ] **Step 1: Write the failing unit tests:** a refused code makes `isCodeWrong` true and editing clears it and the message; `.tooManyAttempts` and `.offline` leave it false; a code arriving from a link clears an old refusal.
- [ ] **Step 2: Run, implement the model, run again.** Expected: FAIL, then PASS.
- [ ] **Step 3: Change `HouseholdTests`:** the join screen shows "Ask them for the 6-character code from their Family tab."; after the refused code, tap the field so the keyboard is up, then `assertAboveKeyboard(refused, in: app)`; then one Delete, and the message goes. The rest stays as it is, including "O0O0O0" being refused, the value "K7M2PQ" from the link, and Join waiting for a tap.
- [ ] **Step 4: Run** UI `HouseholdTests/testJoinLight`. Expected: FAIL on the new line.
- [ ] **Step 5: Restyle the views** to match "Start or join", "Join with a code" and "Join, wrong code":
  - Start: `ScreenTitle`, "Start a new household", its error, "Join with a code" as the outlined button, then the existing line about joining. Scene `.start`.
  - Join: title, the new line in `bodyText` and `Palette.mute`, `CodeField`, error, Join, Back. Scene `.join` while typing, `.codeResting` when not.
  - "You've joined" and "Your household is ready": same words, on the sheet, scene `.signIn`.
- [ ] **Step 6: Run** UI `HouseholdTests` and UNIT (all). Expected: PASS. Compare with the mockups.
- [ ] **Step 7: Commit**: "Welcome: start or join on the table"

---

### Task 6: Which of these is you

**Files:**
- Create: `ios/MealPlanner/Design/Components/PlaceSetting.swift`
- Modify: `ios/MealPlanner/Features/Household/WhichIsYouView.swift`, `ios/MealPlanner/Debug/OfflineHouseholds.swift`, `ios/MealPlanner/Debug/ComponentGallery.swift`
- Delete: `CentredScreen` once nothing uses it. `ScreenTitle` stays, in a file of its own.
- Test: `ios/MealPlannerUITests/HouseholdTests.swift`

**Interfaces:**
- Consumes: `wordsOnCloth()`, `tableScene(.who)`, `TableScreen`, `WhichIsYouModel` (unchanged), `PersonChip`'s wrapping colour index.
- Produces: `PlaceSetting(name: String, index: Int, isBusy: Bool)`; the debug launch argument `-signedIn crowd`: in a household, not yet linked, four adults (Sam, Alex, "Grandma and Grandad", Mia), and linking always fails as offline.

- [ ] **Step 1: Write the failing UI test**, `testFourAdults`, in light, dark and at the largest text size, on `-signedIn crowd`: all four names exist as buttons; each can be reached with `reveal`; "I'm not on the list" can be reached; tapping Alex shows "You're offline. Check your connection and try again."; captures from the title to "I'm not on the list".
- [ ] **Step 2: Run it.** Expected: FAIL, no such people.
- [ ] **Step 3: Implement**, to match "Which is you" on iPhone, iPad and "Which is you, scrolls":
  - `PlaceSetting`: a circle in the person's colour, 136 across (176 when `isCard`), the initial at 0.44 of that, a 7 point `Palette.plateRing` ring, the dishes' shadow. The name is 16 below, Rubik semibold 22 (26 when `isCard`), `Palette.ink`, centred, two lines at most before it wraps further at larger text. The whole thing is one button, labelled by `model.label(for:)`.
  - Two across, centred, 40 apart (56 when `isCard`), rows 32 apart. An odd one out is centred. At accessibility sizes, one column with the name beside a 120 point circle.
  - Title centred, 44 above the settings, at 40 points instead of 32 when `isCard`. On a phone the title starts 92 points from the top of the screen; on a wide window everything is centred. Scrolls when it doesn't fit.
  - "I'm not on the list": a pill, 48 high, `Palette.background` fill, `Palette.brand` words, 38 below.
  - An error sits above the pill on its own `Palette.background` panel, because red on cloth is not a checked pair.
  - Loading: spinner in `Palette.ink`. Failed to load: `TableScreen` with the message, "Try again" and "I'm not on the list".
  - Everything on the cloth is inside one `wordsOnCloth()`, so dishes under it are left out.
- [ ] **Step 4: Run** UI `HouseholdTests` and UNIT (all). Expected: PASS. In the four-adult pictures, no name touches a dish and "Grandma and Grandad" is whole.
- [ ] **Step 5: Commit**: "Welcome: which of these is you, as place settings"

---

### Task 7: Every size, and the picture check

**Files:**
- Modify: whatever the checks below turn up, in the files above
- Test: all UI tests

- [ ] **Step 1: Smallest iPhone.** Shut down the iPhone 18 Pro simulator, then create and boot a temporary one (375 × 667):

```bash
xcrun simctl create "Welcome SE" com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation com.apple.CoreSimulator.SimRuntime.iOS-27-3
```

- [ ] **Step 2: Run** UI `SignInTests` and `HouseholdTests` on it. Expected: PASS at the default and the largest text size. That covers the errors above the keyboard and every button being reachable (Review Focus 4). Then delete "Welcome SE", which this task made, and nothing else.
- [ ] **Step 3: iPad Pro 11-inch, upright and on its side.** Run the same two classes, with one addition to `SignInTests` for iPad only: type an address, rotate, and check the Email field still holds it. Expected: PASS.
- [ ] **Step 4: Narrow iPad window and Reduce Motion, by hand.** In a narrow window the sheet replaces the card. With Reduce Motion on, going from sign in to the code screen fades and nothing slides.
- [ ] **Step 5: Full run on iPhone 18 Pro**: UNIT and UI, everything, once. Then TOKENS. Record the counts.
- [ ] **Step 6: Release build** for a generic iOS device with signing off. Expected: BUILD SUCCEEDED.
- [ ] **Step 7: Side by side.** Put each app picture next to its mockup: iPhone light and dark, iPad light and dark, largest text. List every difference and either fix it or say why it stays. Show Jonny the set.
- [ ] **Step 8: Commit and push** to `claude/charming-ride-n7dety`: "Welcome: checked on every size".

---

## Builder's calls for Jonny to check

The design left these open, or the build showed they were needed.

- **The cloth stays still and only the dishes move.** The mockups used a different part of the cloth on each screen.
- **A soft fade behind the clock and battery**, because the green plate sits right under them. The mockups didn't show the clock.
- **A dish is left out if a name would land on it.** With two adults nothing changes. With three or more, the dishes make room.
- **Five new design values from the mockups**: a plate ring colour, a shadow colour, and three corner sizes. None of the approved values change.
- **An error now sits just above the button** instead of below it, so the keyboard can't cover it. It goes away as soon as you correct the code.
- **The light weave is slightly softer than in the mockups.** At full sharpness its darkest threads made text on it too faint.
