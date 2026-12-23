# Family setup: laying the table

Date: 23 December 2026. Status: direction chosen by Jonny, 23 December 2026. This write-up is waiting for approval.

Pictures, in `2026-12-23-family-setup/`: [main steps](2026-12-23-family-setup/1-main-steps.jpg), [other steps](2026-12-23-family-setup/2-other-steps.jpg), [dark mode](2026-12-23-family-setup/3-dark.jpg), [iPad](2026-12-23-family-setup/4-ipad.jpg), [largest text](2026-12-23-family-setup/5-largest-text.jpg), [smallest iPhone and the notice](2026-12-23-family-setup/6-smallest-iphone-and-notice.jpg), [seven at home](2026-12-23-family-setup/7-seven-at-home.jpg), [changed after checking](2026-12-23-family-setup/8-changed-after-checking.jpg). The last one replaces the same screens in the others. Where pictures differ from the words below, the words win.

Replaces the look, and some of the wording, of Task 8 in `../plans/2026-12-20-plan-3-ios-foundation.md`. Carries on from `2026-12-22-welcome-screens-design.md`.

## Why

Setup is the longest thing the app asks of a parent before it gives anything back. It also takes in every allergy the planner relies on. So it should feel like laying the table for the family, not filling in a form, and nobody should finish it without seeing each allergy written out.

## What it covers

The seven steps between starting a household and the app's main screens, and the notices for when answers could not be kept.

**Not included:** making the weekly plan (Plan 4), changing the family after setup (Plan 5), the tabs, invites and signing out (Task 9).

**It has failed if** an allergy is missed, hidden or lost without the app saying so, if setup takes much more than two minutes for a family of four, or if the table hides a button or an error.

## Approaches

| | What it is | Trade-off |
|---|---|---|
| **A. Laying the table (chosen by Jonny, 23 Dec)** | Each person is a place at the family table. Questions sit on the sheet below. | Carries on from the welcome screens and makes the questions about people. The most layout work, and big families need a tighter table. |
| B. In a sentence | "At home there's Sam, Alex and Leo", built up as you answer. | Friendly and quick to read, but leaves the table behind and is harder to scan for allergies. |
| C. Colour bands | A full-width band of colour for each person. | The clearest list, but looks like a different app. |

## The steps

The table fills the top and a sheet holds the words and the button, as on the welcome screens. Seven dots show progress. Back appears from the second step.

| Step | On the table | On the sheet |
|---|---|---|
| 1. Family | Everyone's place, round the bolognese, and an empty place: "Add a person" | "Let's set up your family". "Give everyone who eats at home a place. Tap a place to change it." "About two minutes. You can change anything later." Button: "That's everyone" |
| 2. Meals together | Porridge, sandwich and traybake, named Breakfast, Lunch and Dinner. Tap to choose: a green ring and a tick. The others are faded | "Which meals do you usually eat together?" "We'll plan one dish for everyone at these. Other meals get planned person by person." |
| 3. Lunch | Everyone's place. Tap one to clear it: the plate goes, leaving a dashed outline and the label "Out" | "On school and work days, who's out at lunchtime?" "Tap a place to clear it. School dinners, packed lunches you don't make, work canteen. We won't plan those." |
| 4. Snacks | Dishes | "How many snacks a day?" A row for each person with minus and plus, 0 to 3 |
| 5. Supermarket | Dishes | "Where do you usually do your big shop?" "We're working on matching prices to your supermarket. For now we use typical UK prices you can change." The twelve choices |
| 6. Budget | Everyone round the traybake | "What's your food budget for the week?" The amount, large, in steps of £5 from £10 to £500. "Just the food in your meal plan. Families like yours often spend about £60 on that." |
| 7. Allergy check | Dishes | "Check everyone's allergies". "We plan around these. Always check packaging too." A row for each person, the switch "I've checked everyone's allergies", and "Plan my week" |

Steps 2 to 6 end with "Next".

### One person's details

Tapping a place opens that person on the sheet, with their plate at the top. It has their name, "This is me", age, allergies, "Vegetarian" and "Won't eat", then "Done" and "Remove Leo". There are no dots and no Back here: "Done" is the way out.

- Setup opens here, on the parent's own details, with the heading and "About two minutes. Start with yourself. You can change anything later."
- "Done" is off until there is a name. The empty name box says "Name or nickname".
- "This is me" shows only for a teen or adult. Choosing it for one person takes it off anyone else.
- "Remove Leo" asks first: "Remove Leo?", with "Remove" and "Cancel". Someone with no name yet has "Remove this person", and goes without asking unless they have an allergy ticked. There is no Remove when only one person is left.
- If the app was closed before someone had a name, their place says "Add a name", and "That's everyone" is off, with "Everyone needs a name."

### Allergies

- Under the seven allergies it says: "Fish includes shellfish, and nuts includes peanuts. We can't check for any other allergy yet." The check says the last sentence again. Without this, a child allergic to mustard would be confirmed as "No allergies".
- On the family step, a person's label shows their allergy with the warning sign. With more than one it shows the number: "3 allergies". It takes the place of "You". The lunch step shows only "Out", as it asks about something else.
- The allergy check always names every allergy in full, on as many lines as it takes, and writes out "No allergies".
- Tapping a row on the check opens that person. "Done" goes straight back to the check, not through the steps again. Each row has a small arrow to show it can be tapped.
- "Plan my week" needs the switch on and a name for everyone. The rules check both, not only the screen.
- Changing a name or an allergy, or adding or removing someone, turns the switch off again.

### Saving

"Plan my week" shows a spinner and everything else is off. If it fails, the message shows above the button in the app's usual words, the answers stay, and tapping again retries. When it works, the phone gives its success tap and the app moves on.

### When answers can't be kept

The app deletes the answers on the phone once setup is over or the parent is signed out, because they hold allergies. It must never do that to answers it hasn't sent without saying so.

**The family was already set up.** Another adult finished first, or an earlier try did save but its reply never arrived. What is saved may lack an allergy the parent has just added.

> **Your family was already set up**
> We kept those answers, not the ones you just gave. Check everyone's allergies.
> OK

It shows over the app's main screens. Once the tabs are built (Task 9), the app is on the Family tab behind it, where everyone's allergies are listed. Task 9 must fetch them: today the app reads only names and ages. They can't be changed there until Plan 5, so the app isn't given to real families before then.

**The parent was signed out part way.** Shown on the sign-in screen:

> **You were signed out**
> We cleared the answers you'd given, to keep them private. Sign in again, then check everyone's allergies.
> OK

Both hold however it happens, including when the app was closed in between. The app remembers on the phone which notice it owes until OK is tapped. It remembers only that, never an allergy. **This is not so today:** if the app is closed before the parent tries again, it opens on the main screens and deletes the unsent answers without a word (`AppModel.updatePhase`).

## Any family, any screen

**Size of family.** Up to four people sit round the dish, with "Add a person" below it. From five, places go three across with the dish in the middle one, and "Add" takes the next space. More than that adds rows, and the screen scrolls. People keep the same place on every step that shows them. On an iPhone's budget step, five or more people are left out, as they are only decoration there.

**Long names** take two lines. They are never cut off or made smaller. If one word is too wide for a place, everyone goes into the list below.

**Large text.** At the accessibility text sizes, people and meals become a list on the sheet, and the table is a strip above it. The screen scrolls.

**Smallest iPhone.** Smaller plates, closer together. Longer steps scroll.

**Keyboard.** It doesn't open by itself. While it is up, the box being typed in stays in view.

**iPad.** The sheet becomes a card: beside the table when the iPad is on its side, under it when upright. There is room for everyone, so the family stays round the table on every step but Meals together. Places can be tapped only on the family and lunch steps, and not while someone's details are open. Elsewhere they are decoration, with allergy labels on the check. A narrow window uses the iPhone layout.

**Dark mode.** The dark cloth and existing dark colours, as on the welcome screens.

**Movement.** Plates slide between steps, and a new person's plate appears in its place. With Reduce Motion on, they fade.

**Accessibility.**
- A place is one button that says everything about the person: "Leo, age 4 to 6, allergies: nuts". It names every allergy, even when the label shows a number.
- On the lunch and meals steps each one also says whether it is selected. Nothing rests on colour alone.
- Words, letters and dashed outlines straight on the cloth use the main text colour. Green ones measured 3.7 to 1 in the cloth's darkest creases, and 4.5 is the minimum. So "Add a person" is not green, as it is in the pictures.
- Everything you tap is at least 44 points.

## Limits

- The approved colours, fonts, corner sizes and spacing in `design/tokens.json` stay as they are. No new pictures and no cost.
- `SetupModel` holds the rules and is already built and tested. It still lacks three: "Done" going back to the allergy check, a name for everyone on the last step, and the notices, which belong in `AppModel`.
- The seven allergies stay as they are. Another kind means changes to the database and the planner, so it is a job of its own.
- Nothing can be changed while the family is being saved, or after.
- UK English, no em dashes.

## My calls, for Jonny to approve

- Saying which allergies the app can't check, rather than adding more now.
- The wording of the two notices.
- Setup opens on the parent's own details, not on an empty table.
- "Done" goes back to the allergy check if you came from there.
- "Remove" asks first.
- Two or more allergies show as a number on the table, and in full on the check.
- New words: "Give everyone who eats at home a place. Tap a place to change it.", "Start with yourself.", "Tap a place to clear it.", "Out", "Add a name", and the sentences about allergies above.
- Gone from the plan's wording: "Who are you cooking for?" and "Add each person who eats at home."

## Left to the builder

Exact places for each screen size, how the welcome screens' table is extended to hold people, and the timing of the movement.

## Done when

- Every step matches its picture on iPhone and iPad, in light and dark.
- A family of four with two allergies can be set up from start to finish without a network, in a test.
- Tests cover one person, five, and nine; two allergies on one person; a long name; and going back from the allergy check to change one.
- Tests show each notice after setup has gone, after the app was closed in between, and not again once OK is tapped.
- A test shows that no path deletes unsent answers without a notice.
- Every button and error can be reached on the smallest supported iPhone, at the default and the largest text size, with the keyboard open.
- The welcome screens' tests still pass.
