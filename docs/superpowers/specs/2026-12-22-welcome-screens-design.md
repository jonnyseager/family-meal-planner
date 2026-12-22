# Welcome screens: the family table

Date: 22 December 2026. Status: approved by Jonny, 22 December 2026.

Mockups: [Meal planner: welcome screens](https://claude.ai/artifact/TZsvQ8rn4r3NkdxWXQyHFp), page "Family table (chosen)".

Adds to section 6 (visual direction) and section 7, item 1 (onboarding) of `2026-12-19-native-ios-app-design.md`.

## Why

The sign-in and joining screens work but are plain: text and buttons on a flat background. They are the first thing a family sees, and the brief is "phenomenal visuals". They should say "meals for everyone at home" before anyone reads a word.

## What it covers

Sign in, email code, start or join, join with a code, which of these is you, and the loading and "try again" screens between them.

**Not included:** family setup (the next design round), the Family tab, invites, and any change to how sign-in or joining works.

**It has failed if** the photos make the screens slower to use, hide a button or an error, or make the text harder to read.

## Approaches

| | What it is | Trade-off |
|---|---|---|
| **A. The family table (chosen by Jonny, 22 Dec)** | Four dishes on one linen cloth, seen from above. The controls sit on a sheet at the bottom. | Uses the photos best and says "family" without words. Needs cut-out plates and a cloth image in the app. |
| B. One dish | One framed photo on each screen. | Closest to the approved Week and Recipe screens, but less of its own character. |
| C. Pantry green | A deep green background with one oversized bowl. | The boldest, but a jump to the light screens that follow. |

## The design

**The table.** A linen cloth fills the screen. The same four dishes lie on it: traybake, bolognese, sandwich and porridge. They change places and size from screen to screen, as in the mockups.

**The sheet.** On iPhone, everything you read or tap sits on a Soft Linen sheet at the bottom, with rounded top corners. It is part of the screen and can't be dragged away. When the keyboard opens, the sheet sits on top of it.

| Screen | What changes |
|---|---|
| Sign in | Same words and controls, on the sheet. |
| Email code | New heading, "Check your email". Six boxes instead of one field. "Send a new code" and "Use a different email" sit side by side. |
| Start or join | "Join with a code" becomes an outlined button instead of a link. |
| Join with a code | Six boxes. The line about asking for the code moves here too. A wrong code turns the box outlines red, with the message under them. |
| Which of these is you | No sheet. Each adult is a large round place setting in their own colour, laid straight on the cloth. |
| Loading | The cloth with a spinner, and no dishes, so nothing flashes past on a quick start. |
| Try again | The message and button on the sheet, with the same words as now. |

**The boxes** are a drawing over one ordinary text field. Filling the code in from Messages or Mail, pasting, deleting and VoiceOver all work as they do for one field. The email code is still checked as soon as it is complete. Join still waits for a tap.

**Dark mode.** The same weave in dark espresso, with the existing dark colours. The photos do not change.

**iPad.** The sheet becomes a card, 460 points wide, in the middle of the table with a dish in each corner. A narrow iPad window uses the iPhone layout.

**Large text and small phones.** The dishes give up their space first, then the screen scrolls. No text is cut off or shrunk. At the accessibility text sizes the six boxes become one plain field, and the place settings become a list with the name beside each circle.

**More than two adults.** Two across, centred, scrolling if needed. Long names take two lines.

**Movement.** The dishes slide to their new places between screens. With Reduce Motion on, screens fade instead.

**Accessibility.** The cloth and dishes are decoration and hidden from VoiceOver. Text laid straight on the cloth uses the main text colour, which measures at least 4.8 to 1 against all but the most extreme 0.1% of the cloth (4.5 is the minimum). Everything you tap is at least 44 points.

## Pictures

- Cloth: made by joining the clear edges of three approved recipe photos, with a dark version. No new photos and no cost.
- Dishes: the four approved photos, cut out round the plate, so shadows can be drawn for light and dark.
- They ship inside the app, so the first screen works offline. Limit: 2 MB for all of them.

## Limits

- The approved colours, fonts, corner sizes and spacing in `design/tokens.json` stay as they are.
- The sheet and "I'm not on the list" sit on the plain background colour. Error text on it is a new pair for `design/check-contrast.ts` (5.7 to 1 light, 8.0 to 1 dark).
- UK English, no em dashes. The only new wording is "Check your email" and "Ask them for the 6-character code from their Family tab."

## My calls, approved by Jonny

- No dishes on the loading screen.
- The dishes slide between screens.
- One plain field instead of six boxes at the accessibility text sizes.
- "Join with a code" as a button.

## Left to the builder

How the dishes are placed for each screen size, how the pictures are compressed, and the timing of the movement.

## Done when

- Every screen above matches its mockup on iPhone and iPad, in light and dark.
- All the existing sign-in and joining tests still pass.
- New tests cover typing, pasting and deleting in the six boxes, and a wrong code.
- Every button and error can be reached on the smallest supported iPhone, at the default and the largest text size, with the keyboard open.
