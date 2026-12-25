# Family setup: what a parent sees, decisions made, and what to try on an iPhone

Goes with the design (`docs/superpowers/specs/2026-12-23-family-setup-design.md`) and the plan (`2026-12-23-family-setup.md`). Family setup is built and checked on simulators of an iPhone, the smallest iPhone and an iPad. The first half of this is for you. Sections 6 to 8 are for whoever builds the next part.

**Before any real family uses it:** allergies can't be changed after setup until Plan 5. The Family tab now shows them.

The first screen says "You can change anything later." That is true all the way through setup. Afterwards it is not true yet, of anything given in setup: not names, ages, allergies, meals, snacks, supermarket or budget. Plan 5 is what makes it true.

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

- **"Your family was already set up"**, if another adult finished first. A parent can also see it about their own family: if their first try was saved but the reply never reached the phone, the second try is turned away.
- **"You were signed out"**, if that happened part way.

After "Plan my week" the app opens on its four tabs. The Family tab has everyone round the table with their allergies. The other three only say what is coming.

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
| 19 | A tap is ignored if your finger came down before the screen in front of you had been there for just under half a second. A finger left resting on someone's details can't change them once they are closed | Something new is under your finger by then. The second tap of a quick double tap could turn an allergy on or off, or turn on "I've checked everyone's allergies" | One number |

## 3. Small things left undone

None of these loses an allergy or stops anyone finishing.

- On an iPhone with the keyboard up, the bottom edge of the "Won't eat" box is under the row of suggested words. What is typed is clear, and the screen scrolls.
- With VoiceOver on, tapping Done on a person starts the reading again from the top of the step, not from that person. Their details have no heading, but VoiceOver starts on the name box and reads the name.
- If the server has just taken the family and the sign-in ends before its reply arrives, the app still says "You were signed out" and that the answers were cleared. It is wrong in the safe direction: it asks for the allergies to be checked.
- "Your family was already set up" could show for a moment while a slow save is still waiting for its reply. It goes away by itself. It has not been seen to happen.
- On an iPad, for a few frames as a person's details open or close, some of them are drawn outside the card.
- The switch on the allergy check is drawn about 2 points past the edge of the card. That is how Apple draws it.
- No automatic test can see that the allergy words on the check are whole. It checks what they say and how tall the row is, and I looked at the pictures at every size.
- iOS can still put its own spelling correction into a name or "Won't eat" just after Done is tapped. It goes to the right person, and a changed name turns the "checked" switch off.
- The short wait in number 19 doesn't cover arriving in setup from the screen before it. The household is made and read back first, so a second tap is very unlikely to land on anything, and the allergy check would show it.
- A finger resting on "Remove" while Done is tapped might bring up "Remove Leo?" as the details close. It always asks, so nobody can go without a yes. To be put right with the way out of setup.
- A sideways swipe along the switch's row on the allergy check may turn the switch over. Not tried.
- Once, on the simulated iPad, a tap on "That's everyone" did nothing. It could not be made to happen again in 71 more taps, and the cause was not found.

## 4. How it was tested

Every step was opened, scrolled to its last button, photographed and looked at: light, dark, and in the largest text size. In small iPad windows that is so for three of the five sizes (375 by 486, 692 by 486 and 709 by 561). The pictures of the other two (587 by 486 and 506 by 553) mostly show the tops of the steps.

| | Passed |
|---|---|
| Rules and measurements, without a screen | 397 |
| iPhone 18 Pro, setup | 38 of 38 |
| The smallest iPhone (375 by 667), setup | 38 of 38 |
| iPad Pro 11-inch upright, setup | 40 of 40 |
| The same on its side | 39 of 39 |
| Small iPad windows, down to 375 by 486 | Five sizes of window |
| App Store build | Builds, with none of the offline demos in it |

The numbers for setup leave out tests that are only for another device, or for an iPad the other way up. All but the last two rows ran on 25 December 2026. The App Store build was made late on 24 December. The small windows were tried early that day, before the changes to how taps are taken and to the code that seats the family. They are to be tried again at the end of the Family tab's work (Task 5 of `2026-12-24-family-tab.md`).

Signing in, and starting or joining a household, also passed on the iPad both ways up: 17 of 17 each way.

Also watched frame by frame: the plates sliding from step to step, and the same with Reduce Motion on, on an iPhone and an iPad.

**On a real iPhone and iPad.** On 24 December Jonny installed it on an iPhone 15 Pro and an iPad Pro 11-inch, signed in with a code by email, went through setup and saved a family to the test server. Setup itself was tried on both with the offline practice version. In Jonny's words, "it worked perfectly". Not known: which of the points in section 5 were looked at one by one, apart from VoiceOver.

**VoiceOver on a real iPhone.** On 25 December Jonny tried it on the iPhone 15 Pro, in the practice version. The steps given were about 20 double taps on the switch on the allergy check, then opening Leo, changing an allergy and tapping Done. In Jonny's words, "All worked".

**What the rounds of 24 December put right,** each seen to go wrong first and tested since:

- **The switch on the allergy check** missed about one tap in 40 (7 of 293). The whole row now takes the tap: none missed in 600.
- **Two quick taps on a slow phone** could still change an allergy, because the app went by when it got round to a tap. It now goes by when the finger came down. Two quick taps on "That's everyone" could also skip the meals step.
- **Two fingers at once:** with one resting on "Nuts" while another tapped Done, Leo's nut allergy came off. Someone's details can now change only while they are open.
- Scrolling with a trackpad or mouse on an iPad was checked and still works after a step changes.

**What the two rounds before that put right:** two quick taps on someone's row in the allergy check could turn one of their allergies off, or another one on, and two quick taps on Done could turn on "I've checked everyone's allergies" (number 19 in the table above). On an iPhone with VoiceOver on, touching "Back" could find the step dots instead, because they were read as lying over it. The phone gave its small bump for success even when another family had been kept.

Before that: in small iPad windows, a meal's name on the plate below it, "Back" under the window's own buttons, and dishes running off the edge. With Reduce Motion on, an iPad still slid two things. VoiceOver read "Add a person" before the fourth person at the table, and on an iPad on its side it mixed the table with the words beside it.

## 5. To try on a real iPhone

**Getting it onto the iPhone**

1. Plug the iPhone into the Mac, unlock it, and tap Trust if it asks.
2. Open `ios/MealPlanner.xcodeproj` in Xcode. If the file is missing, ask for the project to be generated again.
3. At the top of the window, choose the iPhone in place of a simulator, then press the Run button (the triangle).
4. If the iPhone says Developer Mode is needed: Settings, Privacy & Security, Developer Mode, on. It restarts, then press Run again.

This version uses the test server, never the live one.

**Seeing setup as often as you like.** Setup shows only for a household with nobody in it, and there is no sign-out button yet (it comes in Task 9), so with a real sign-in you may see it only once. To see it again and again with nothing sent anywhere: in Xcode choose Product, Scheme, Edit Scheme, then Run and Arguments, and add `-signedIn setup`. Untick it to go back to the real thing. Add `-setupDraft four` as well to start with a family of four already at the table. If what you added has gone, ask for the project to be generated again.

**What to look for**

A simulator can't show these, or not fully. The first three matter most. The third was done on 24 December, and the first two on 25 December.

1. **VoiceOver on the allergy check:** double tap the switch. It should go on once, and off again with the next double tap. "Plan my week" should follow it. In the simulator, 5 double taps of 196 did nothing, and why isn't known. On the real iPhone all worked.
2. **VoiceOver on a person:** open someone, change an allergy, tap Done. It should be clear whose details they are, and easy to find the way back to the table.
3. **Signing in and going straight into setup,** once, for real, but with made-up names and not your own family's: what you give can't be changed afterwards yet. Then close the app part way through, open it again, and finish. What you gave should all still be there.
4. A tap on a plate and on the switch gives a small bump you can feel.
5. Go through the steps as fast as you like. A tap in the first half a second or so of a new screen is ignored on purpose (number 19 in section 2). If it ever feels as if the app misses a tap, say so.
6. Typing a name and a "Won't eat" with your own keyboard, with its spelling corrections. What you see in the box is what should be kept.
7. The plates sliding from step to step: smooth, and not too much. Then with Settings, Accessibility, Motion, Reduce Motion on: they fade in place.
8. Everything within reach of one thumb, and nothing too faint to read in a bright kitchen or in dark mode.
9. On an iPad, if there is one to hand: turn it round in the middle of typing a name.

## 6. For Task 9 of Plan 3 (the tabs, invites and sign out)

These come from setup, and the design counts on them. The first two are done, in the Family tab's own plan (`2026-12-24-family-tab.md`). The rest are still to do.

- **The Family tab must be the one showing behind "Your family was already set up".** The notice sends the parent there to check the allergies.
- **The Family tab must show allergies.** If they can't be read, it must say so: never "No allergies" for a family whose allergies did not arrive.
- **The sign-out button.** Once there is one, sign out part way through setup and look: "You were signed out" is only for when it happened by itself.
- **Before the way answers are kept on the phone is ever changed:** answers that a later version can't read, allergies included, are replaced without a word. No version can cause that today. Whoever first changes how `SetupDraft` is stored must deal with it before that, by reading the old kind too or by telling the parent.
- What else the final review of setup asks of Task 9, a way out of setup above all, is written into the task itself.

## 7. Decisions behind the scenes

**In the app**

- All seven steps are one screen, `SetupFlowView`, so that what is on the table can slide between them. `SetupTable` lays the cloth, `SetupModel` holds the rules, and `SetupLayout` picks one of three shapes: a sheet under 600 points wide, a card beside the table when the window is wider than tall, and a card under it otherwise.
- It is the same screen in all three shapes, so typing survives an iPad being turned or its window being resized.
- The table is measured, not guessed: a place is used only where the widest word of everyone's name fits it.
- The answers, allergies included, are kept in one place on the phone until they are saved, and cleared as soon as they are. They are not kept anywhere else and not written to any log.
- A save whose reply was lost is sent again, because the app can't tell whether it got through. If it had, the server refuses the second one, and that refusal is what stops a second family, so it must stay. Only a save that the server confirmed, but that could not be read back, is never sent again: from then on the app only reads.
- The smallest window an 11-inch iPad allows is 375 by 486. No smaller limit is set in the app.

**In the tests**

- `-signedIn setup` and its relatives stand in for the server, so no test touches the real one. `ios/README.md` lists how to use them. They are not in the version people download.
- XCUITest's own `doubleTap()` can't stand in for a person's, or for VoiceOver's: its second touch goes down in the instant the first lifts. `touchTwice` in `ScreenHelpers.swift` leaves a gap, with parts of XCTest that Apple does not document, so a new Xcode may break it. With a gap, VoiceOver in the simulator takes it as its own, and turned the switch on, off and on again, once each time. A real finger tried it on 25 December, and all worked.
- `SetupFlowTests` is about 1,230 lines and `SetupModelTests` about 1,360. Split them before adding much more.
- Not covered by a screen test: a family that was saved but could not be read back, and a real touch turned away by the wait in number 19 on time alone. Unit tests cover both.
- The double tap tests would still pass if a new Xcode dropped the second touch. A test where both touches must count is in Task 5 of the Family tab's plan.
- The test of the clock's height fails on an iPhone that is not in its list.

## 8. Still on the test server

The test household "Our family" and its test account are still on `ios-dev`. Setup's tests added nothing to them. The made-up family Jonny saved on 24 December is there too. They are deleted only when asked.

## 9. Every decision made while building, in order

Kept here because the working notes are deleted once setup is finished. "Number" means the table in section 2. The last column is what it costs if the decision was wrong.

| Decision | If wrong |
|---|---|
| The list of people uses the app's usual row, which grows with the text size | A small restyle |
| Test runs stop when the Mac has under 4.5 GB free, not 7 | A run could be cut short |
| Seating the family was given to a stronger builder than the other tasks, because everything else hangs on it | Nothing |
| Three small faults in the notices were fixed at once: a notice stays until OK, and answers are never dropped in silence | A few more lines |
| Differences from the pictures that stand: smaller plates from five people (number 3), outer places move out for a long name before a list is tried, 16 point labels on a card, a button on steps that were not built yet | A small restyle |
| Small review points were carried into the next task that touched the same files (three times), and those of the last task into one final round | Larger changes to review, or an hour's delay |
| Smaller plates are tried before a list (number 3) | A small restyle |
| Four spacings follow the drawings rather than the usual steps | Looks only |
| "Remove Leo?" is a box in the middle (number 1) | One line |
| The first sheet can sit 15 points lower (number 7) | Looks only |
| Plates stay still while a name is typed on an iPad (number 6) | One line |
| A budget nobody has touched follows the family's size (number 12) | A small change |
| The lunch hint, as a list, leaves out "Tap a place to clear it." (number 10) | One line |
| The budget figure may shrink at the largest text size (number 13) | Looks only |
| Meals together is a list in windows up to 818 points wide (number 9) | Between 794 and 818, a table that would just fit is a list |
| The dishes above the list at the largest text size (number 14) | Two positions |
| The switch is drawn about 2 points past the card (section 3) | Looks only |
| VoiceOver goes back to the top of the step after Done (section 3) | One change of focus |
| Quick second taps are guarded against, whether or not they were seen to do harm, because it is allergies (number 19) | One thing to take out |
| "You can change anything later." stays, and no real family uses the app before Plan 5 | One line of words |
| The way out of setup, and reading again after a failed save, wait for the Family tab | Someone could be stuck in setup until then |
| No new pictures for two of the five small windows. Section 4 says so instead | None |
| The first missed tap on the allergy check's switch was not called a fault. When it was seen again, the whole row was made to take the tap (section 4) | About an hour's work |
| The test that both touches of a double tap count, and the test that a screen really leaves and comes back, wait for the Family tab | After an Xcode update the guard could break and no test would say so |
| The guard does not cover arriving in setup (section 3) | A tick on the parent's own row, which the check shows |
| With nine people, the button needing a scroll was the test's fault (number 16) | A parent taps the edge of the button and has to tap again |
| "This is me" comes back when an age is changed and changed back. Built with the Family tab | A few lines nobody needed |
| Two missed taps on the simulated iPad were left as they are, once no fault was found (section 3) | Now and then a tap has to be made twice |
| Scrolling with a trackpad was proved rather than assumed | About an hour |
| A finger resting on an allergy while another taps Done was fixed (section 4) | None |
| VoiceOver acting within half a second of a change of screen is not guarded against: nobody is that quick | None expected |
| iOS may still correct spelling just after Done (section 3) | A last word lands on someone just closed, and it is the right person |
| Setup's last runs waited for the Family tab's seating changes | Setup finished half a day later |

**Small points put off,** beyond those in sections 3 and 7: one test checks going forwards where its name says back; one check for being signed out can never fail; a notice comes back only if iOS says it closed; "Done" closes whoever is open rather than the person whose page it is on, which changes no answer; the switch's row is built from two switches, and a simpler one was kept in mind in case VoiceOver missed taps on a real iPhone, which it did not; why its taps were missed in the simulator is not explained; one line of a test file is too long.
