# Welcome screens: decisions made, and what to try on an iPhone

Goes with the design (`docs/superpowers/specs/2026-12-22-welcome-screens-design.md`) and the plan (`2026-12-22-welcome-screens.md`). The design left some things open, and the build turned up others. These are the calls that were made, so that any of them can be changed.

## 1. Decisions you can see

Tell me the number of any you want changed.

| | What was decided | Why | What changing it takes |
|---|---|---|---|
| 1 | With a big family there may be no dishes on "Which of these is you?": from three adults on an iPhone, from four on an upright iPad, and always on the smallest iPhone | A dish under a name makes the name hard to read | A new arrangement for that screen |
| 2 | One long name puts the whole family in a single column, with each name beside its circle | Two circles side by side leave no room for it, and a name should never be cut off or split | A new rule for long names |
| 3 | For such a family the heading moves up and left when the names arrive | Nothing is known about the names until they load | Small |
| 4 | At the largest text size, names are about 15% smaller than in the mockup | So that "Grandma" fits beside the circle in one piece | One number |
| 5 | At the largest text size, an email address splits across two lines, and the example address in the email error gets a hyphen | An address is one long word, and all of it can still be read | Small |
| 6 | At the largest text sizes, a wrong code has a message but no red outline | The six boxes become one plain field there | Small |
| 7 | On the smallest iPhone, with the email error showing, the keyboard covers the bottom edge of "Email me a code" | The words are clear and the screen scrolls | Small |
| 8 | Buttons are 50 points tall with 16 between them. The mockup has 52 and 10 | The app's own spacing is used on every screen | One number, but it changes every screen |
| 9 | On the iPad card, the words and buttons sit about 10 points further in than in the mockup | The Apple button can't be any wider | None: it is Apple's limit |
| 10 | With Reduce Motion on, the dishes fade and the words change at once | The design asks for fading and doesn't say of what | Small |
| 11 | Some dishes slide when an iPad window is resized between the narrow and the wide layout | The two layouts have different dishes, so some have to come or go | Small |
| 12 | Pasting a whole message picks out the invite code. If there is a link, the link wins. Otherwise it takes a six-character word with a number in it, then one in capitals | Copying a chat message copies all of it | Small. An odd word such as PLEASE can be taken for a code that has no number in it, and then has to be cleared |
| 13 | Pasting words with no code in them fills the boxes with their first six letters | Nothing is sent until Join is tapped | Small |
| 14 | With a real keyboard on an iPad, a full row of boxes doesn't show that it is the one being typed in, and Select All shows nothing | The mockups show nothing there | Small design change |
| 15 | A name with a hyphen, like Anne-Marie, can bring in the single column a little early | It counts as one long word | Small |

## 2. Decisions behind the scenes

**In the app**

- The six boxes are drawn over Apple's older text field. The newer one lost letters typed quickly: "k7m2" became "K72". If that is wrong, the field is one file to change.
- The email code looks for exactly six digits in a row first, so that "Your 6-digit code is 123456" gives 123456 and not 612345.
- Each screen owns its own arrangement of dishes, so that a screen on its way out can't lay the table for the next one.
- The join screen puts the keyboard away a moment after the keyboard's own Join key is pressed. It may not be needed: the check that would show it was refused by the permission check, and was not run another way. If it isn't needed, it is three spare lines.
- The number pad needed no fix for staying up after the sixth digit. It did so only when a test typed for it. If that is wrong, it will show on a real iPhone (section 4).
- The "try again" screen for the list of people looks like the other "try again" screens.
- The smudge in the photographed cloth was mended straight away, not left for later.

**In the tests**

- Errors are checked to be above the keyboard at the ordinary text size, and to scroll clear of it at the largest size, where both can't fit at once.
- The offline stand-in for the server holds each reply until the test lets it go, instead of tests waiting a fixed time.
- Two extra offline demos were added, for a large family and for a list that can't be read. They are not in the version people download.
- The simulators sometimes hide their on-screen keyboard. An iOS setting on the simulator was changed for some runs so that it showed, and then put back. `ios/README.md` says how.
- Task 7 was done in two halves, each with its own review, and its runs went in small batches as the Mac was short of memory and disk space.
- One test on the iPad now waits for the screen to be still before it taps. That the tap was lost for that reason is likely, not proven.

## 3. Small things left undone

None of these stops anyone signing in or joining.

- No test on a real screen checks that the boxes turn red after a wrong code. The pictures show that they do.
- The tests would not notice a message half hidden under the clock. The app scrolls new messages into view, and every picture was looked at.
- After a wrong code, if sending a new one then fails, typing the old code again keeps the second message and does not turn the boxes red.
- If the text size is changed to one of the largest while someone is typing a code, the keyboard closes. What they typed stays.
- On very tall windows the cloth is enlarged slightly. It still fills the screen.
- The script that made the pictures has a few rough edges. It is run by hand, and only if the pictures change.
- The dark mode sign-in test failed once on the iPhone when a tap on the code didn't register. The cause is not known. Run five times since, it passed three times and failed twice only because the simulator hid its keyboard. Watch for it on a real iPhone.
- The tests take the top of the keyboard to be slightly higher than it is, which only makes them stricter. None covers typing on in boxes that are already red.

**How it was tested,** on the finished code (297d9e9):

| | Passed |
|---|---|
| Unit tests | 181 of 181 |
| iPhone 18 Pro, every screen test | 27, and one skipped that is only for the iPad |
| iPad Pro 11-inch, sign-in and household tests, upright | 17 of 17 |
| The same on its side | 17 of 17 |
| App Store build | Builds, with none of the offline demos in it |

The smallest iPhone (375 by 667) passed all 16 tests that apply to it just before the last fixes, and was not run again after them.

## 4. To try on a real iPhone

**Getting it onto the iPhone**

1. Plug the iPhone into the Mac, unlock it, and tap Trust if it asks.
2. Open `ios/MealPlanner.xcodeproj` in Xcode.
3. At the top of the window, choose the iPhone in place of a simulator, then press the Run button (the triangle).
4. If the iPhone says Developer Mode is needed: Settings, Privacy & Security, Developer Mode, on. It restarts, then press Run again.

This version uses the test server, never the live one. The test server sends about two emails an hour.

**There is no sign-out button yet** (it comes in Plan 3, Task 9), so only one way of signing in can be tried for now, and deleting the app may not sign you out. Start with Sign in with Apple, and leave the emailed code until there is a button.

**What to look for**

A simulator can't show these. The first four matter most.

1. **Sign in with Apple** works from start to finish.
2. **The code from the email is offered above the keyboard,** and one tap fills it in and signs you in. Then the same after a wrong code: the new one replaces it.
3. **The number pad goes away** after the sixth digit, typed, pasted and filled in with one tap.
4. **Half an email address,** then Send on the keyboard: the message shows, and the keyboard is not in its way.
5. VoiceOver: each screen is read in a sensible order, and it lands somewhere useful after "Email me a code".
6. A Bluetooth keyboard: typing a code, Delete, and Return on the join screen.
7. Increase Contrast and Smart Invert: everything can still be read.
8. On an iPad, if there is one to hand: joining with the iPad on its side, and "Use a different email" with the keyboard up.

## 5. For family setup (Plan 3, Task 8)

- Decide first whether it uses the table: the sheet has a fixed width of 375 and no button pinned to the bottom, and Task 8 asks for up to 560 on an iPad.
- `.setup` is not in RootView's list of phases with the table behind them.
- Only one message, and one block of words on the cloth, can be on a screen at a time.
- The one or two column layout lives in `WhichIsYouView`, and has to move out before it can be used again.
- In UI tests, tap the keyboard's own keys for anything that ends typing.

For Task 9: look at the table as someone signs out, once there is a button for it.

## 6. Still on the test server

The test household "Our family" and its test account are still on `ios-dev`. They do no harm there, and are deleted only when asked.
