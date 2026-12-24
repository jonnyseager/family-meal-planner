# Family setup: what a parent sees, decisions made, and what to try on an iPhone

Goes with the design (`docs/superpowers/specs/2026-12-23-family-setup-design.md`) and the plan (`2026-12-23-family-setup.md`). Family setup is built and checked on simulators of an iPhone, the smallest iPhone and an iPad. The first half of this is for you. Sections 6 to 8 are for whoever builds the next part.

**Before any real family uses it:** allergies can't be changed after setup until Plan 5, and nothing shows them until the Family tab is built (Plan 3, Task 9).

## 1. What a parent now sees

After signing in and starting a household, seven short steps lay the table for the family.

1. **Their own details,** then a place at the table for each person. Tapping a place opens that person: name, "This is me", age, allergies, vegetarian and what they won't eat.
2. **Meals together:** tap Breakfast, Lunch or Dinner.
3. **Lunch:** tap a place to clear it for anyone who is out on school and work days.
4. **Snacks,** 0 to 3 a day for each person.
5. **Supermarket.**
6. **Budget,** starting at what families like theirs often spend.
7. **The allergy check.** Everyone's allergies are written out in full, or "No allergies". Tapping someone opens them to change it. "Plan my week" stays off until the switch "I've checked everyone's allergies" is on, and any change to a name, an allergy or who is at home turns the switch off again.

If the app is closed part way, the answers are still there next time. If saving fails, a message says why, the answers stay, and the button tries again.

If answers can't be kept, the app says so, and says it again after being closed, until OK is tapped:

- **"Your family was already set up"**, if another adult finished first.
- **"You were signed out"**, if that happened part way.

After "Plan my week" the app shows only the word "Ready" for now. The real screens come in Task 9.

## 2. Decisions you can see

Tell me the number of any you want changed.

| | What was decided | Why | What changing it takes |
|---|---|---|---|
| 1 | "Remove Leo?" is a box in the middle of the screen, not a menu from the bottom | On an iPhone the menu has no Cancel button, and the design asks for one | One line |
| 2 | "Add a person" is in dark ink, not green as in the pictures | Green on the cloth is too faint to read in places | None advised: it is about being able to read it |
| 3 | From five people, any iPhone has smaller plates. Smaller plates are also tried before giving up on places | It keeps everyone at the table for longer | Small |
| 4 | If one word of a name is too wide even then, the whole family becomes a list | A name is never cut off, split or made smaller | A new rule for long names |
| 5 | "Grandma and Grandad" takes three lines. The design says two | The other choice was to cut it off | Small |
| 6 | On an iPad, nobody's plate moves while a name is typed. Places or list is settled by Done | Plates jumping about at every letter was distracting | One line |
| 7 | The first screen's sheet can sit about 15 points lower than drawn | Otherwise it jumps at the first letter typed | Small |
| 8 | Meals together on an iPad is my own arrangement: the iPhone's, larger | There was no picture of it | Small, with a picture to go by |
| 9 | In some smaller iPad windows, Meals together is a list | The plates would be cut off, or a name would be on the plate below it | Small |
| 10 | When the lunch step is a list, its hint leaves out "Tap a place to clear it." | There is no place to tap | One line |
| 11 | On an iPhone, the budget step leaves the family off the table from five people (as designed), and also when someone's name has no room | They are only decoration there | Small |
| 12 | A budget nobody has touched follows the family's size if someone is added later. One that was changed is kept | The amount and the sentence under it would disagree | One line |
| 13 | At the largest text size, the budget figure may shrink to fit | It is a number, not a name, an allergy or a message, which never shrink | Small |
| 14 | At the largest text size, the dishes above the list are the sandwich and the bolognese. The picture has the bolognese and the porridge | It matches the other steps | Two positions |
| 15 | Every row on the allergy check has a small arrow, and "We can't check for any other allergy yet." is there every time | The design's words ask for it, though some pictures lack it | None |
| 16 | With nine people on an upright iPad, the allergy check starts near the bottom of the screen, with two rows showing until you scroll | The family stays round the table, as designed. The switch and the button come after every row, so nobody can finish without passing them all | A new arrangement for big families |
| 17 | In a small iPad window, the dishes above a list are smaller, and "Back" and the dots sit further right | The dishes ran off the edge, and "Back" was under the window's own close, shrink and grow buttons | Small |
| 18 | A notice waits just over half a second if another message has only just closed | iOS drops a message put up too soon after another | One number |

## 3. Small things left undone

None of these loses an allergy or stops anyone finishing.

- On an iPhone with the keyboard up, the bottom edge of the "Won't eat" box is under the row of suggested words. What is typed is clear, and the screen scrolls.
- With VoiceOver on, tapping Done on a person starts the reading again from the top of the step, not from that person. Their details have no heading, but VoiceOver starts on the name box and reads the name.
- If the server has just taken the family and the sign-in ends before its reply arrives, the app still says "You were signed out" and that the answers were cleared. It is wrong in the safe direction: it asks for the allergies to be checked.
- "Your family was already set up" could show for a moment while a slow save is still waiting for its reply. It goes away by itself. It has not been seen to happen.
- Answers kept on the phone that a later version can't read are replaced without a word. That can't happen until the way they are kept is changed, and has to be dealt with before it is.
- The switch on the allergy check is drawn about 2 points past the edge of the card. That is how Apple draws it.
- No automatic test can see that the allergy words on the check are whole. It checks what they say and how tall the row is, and I looked at the pictures at every size.

## 4. How it was tested

Every step was opened, scrolled to its last button, photographed and looked at: light, dark, and in the largest text size.

| | Passed |
|---|---|
| Rules and measurements, without a screen | 317, and one skipped that needs the test server |
| iPhone 18 Pro, every screen test in the app | 55, and three skipped that are only for the iPad |
| The smallest iPhone (375 by 667), setup | 28 of 28 |
| iPad Pro 11-inch upright, setup | 29 of 29 |
| The same on its side | 28 of 28 |
| Small iPad windows, down to 375 by 486, all seven steps | Six sizes of window |
| App Store build | Builds, with none of the offline demos in it |

The numbers for setup leave out tests that are only for another device. The two iPhone lines at the top and the App Store build are from the finished code (3c81bfd). The smallest iPhone, the small windows and most of the iPad's tests ran shortly before the last small fixes, and were not all run again: what changed after them is how things move with Reduce Motion on, and the order VoiceOver reads in. Both were checked again on the usual iPhone and the iPad.

Also watched frame by frame: the plates sliding from step to step, and the same with Reduce Motion on, on an iPhone and an iPad.

Not tried: a real iPhone or iPad, and saving to the real server from these screens. Section 5 is about that.

**What this last round put right:** in small iPad windows, a meal's name on the plate below it, "Back" under the window's own buttons, and dishes running off the edge. With Reduce Motion on, an iPad still slid two things. VoiceOver read "Add a person" before the fourth person at the table, and on an iPad on its side it mixed the table with the words beside it.

## 5. To try on a real iPhone

**Getting it onto the iPhone**

1. Plug the iPhone into the Mac, unlock it, and tap Trust if it asks.
2. Open `ios/MealPlanner.xcodeproj` in Xcode.
3. At the top of the window, choose the iPhone in place of a simulator, then press the Run button (the triangle).
4. If the iPhone says Developer Mode is needed: Settings, Privacy & Security, Developer Mode, on. It restarts, then press Run again.

This version uses the test server, never the live one.

**Seeing setup as often as you like.** Setup shows only for a household with nobody in it, and there is no sign-out button yet (it comes in Task 9), so with a real sign-in you may see it only once. To see it again and again with nothing sent anywhere: in Xcode choose Product, Scheme, Edit Scheme, then Run and Arguments, and add `-signedIn setup`. Untick it to go back to the real thing. Add `-setupDraft four` as well to start with a family of four already at the table.

**What to look for**

A simulator can't show these, or not fully. The first three matter most.

1. **VoiceOver on the allergy check:** double tap the switch. It should go on once, and off again with the next double tap. "Plan my week" should follow it.
2. **VoiceOver on a person:** open someone, change an allergy, tap Done. It should be clear whose details they are, and easy to find the way back to the table.
3. **Signing in and going straight into setup,** once, for real, with your own family. Then close the app part way through, open it again, and finish. Your details should all still be there.
4. A tap on a plate and on the switch gives a small bump you can feel.
5. Typing a name and a "Won't eat" with your own keyboard, with its spelling corrections. What you see in the box is what should be kept.
6. The plates sliding from step to step: smooth, and not too much. Then with Settings, Accessibility, Motion, Reduce Motion on: they fade in place.
7. Everything within reach of one thumb, and nothing too faint to read in a bright kitchen or in dark mode.
8. On an iPad, if there is one to hand: turn it round in the middle of typing a name.

## 6. For Task 9 of Plan 3 (the tabs, invites and sign out)

These come from setup, and the design counts on them.

- **The Family tab must be the one showing behind "Your family was already set up".** The notice sends the parent there to check the allergies.
- **The Family tab must show allergies.** `members()` in `HouseholdService` fetches only names and ages (`id, name, age, position`), so add the allergies to it and to `MemberSummary`. "Which of these is you?" uses the same call. If the allergies can't be read, say so: never show "No allergies" for a family whose allergies did not arrive.
- **The sign-out button.** Once there is one, sign out part way through setup and look: "You were signed out" is only for when it happened by itself.
- `RootView` shows a placeholder reading "Ready" where the tabs go.

## 7. Decisions behind the scenes

**In the app**

- All seven steps are one screen, `SetupFlowView`, so that what is on the table can slide between them. `SetupTable` lays the cloth, `SetupModel` holds the rules, and `SetupLayout` picks one of three shapes: a sheet under 600 points wide, a card beside the table when the window is wider than tall, and a card under it otherwise.
- It is the same screen in all three shapes, so typing survives an iPad being turned or its window being resized.
- The table is measured, not guessed: a place is used only where the widest word of everyone's name fits it.
- The answers, allergies included, are kept in one place on the phone until they are saved, and cleared as soon as they are. They are not kept anywhere else and not written to any log.
- The family is sent once. A save that got through but whose reply was lost is only read back, never sent again.
- The smallest window an 11-inch iPad allows is 375 by 486. No smaller limit is set in the app.

**In the tests**

- `-signedIn setup` and its relatives stand in for the server, so no test touches the real one. `ios/README.md` lists how to use them. They are not in the version people download.
- XCUITest can't double tap as VoiceOver does, so the switch was checked by asking the running app to activate it the way VoiceOver does. That is why it is first on your list.
- `SetupFlowTests` is about 980 lines and `SetupModelTests` about 1,250. Split them before adding much more.
- One test in `SetupModelTests` says it covers going on and going back, but covers only going on. A second check for having been signed out, after a save, can never fail. Both are harmless.

## 8. Still on the test server

The test household "Our family" and its test account are still on `ios-dev`. Setup's tests added nothing to them. They are deleted only when asked.
