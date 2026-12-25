# The tabs, the Family page, invites and leaving

Date: 24 December 2026. Status: look approved by Jonny, 24 December 2026 ("go with A, then the rest as you show"). What was settled afterwards, without asking, is listed at the end.

Pictures, in `2026-12-24-family-tab/`: [the Family page](2026-12-24-family-tab/1-family.jpg), [inviting](2026-12-24-family-tab/2-invite.jpg), [signing out and leaving](2026-12-24-family-tab/3-leaving.jpg), [the way out of setup](2026-12-24-family-tab/4-way-out.jpg), [only when needed](2026-12-24-family-tab/5-when-needed.jpg), [iPad](2026-12-24-family-tab/6-ipad.jpg), [dark mode](2026-12-24-family-tab/7-dark.jpg). Where pictures differ from the words below, the words win.

Replaces Task 9 in `../plans/2026-12-20-plan-3-ios-foundation.md`. Carries on from `2026-12-23-family-setup-design.md`.

## Why

After setup the app shows only the word "Ready". A parent needs somewhere to land, a page where they can see what was saved, allergies above all, a way to bring in the other parent, and a way out if they went in by mistake.

**It has failed if** the Family page leaves out an allergy or says "No allergies" when it doesn't know, if looking at an invite stops one already sent from working, if someone deletes their family without being told, or if anyone can get stuck.

**Not included:** weekly plans, the shopping list and recipes (Plans 4 and 5), changing the family after setup and a photo for each person (Plan 5), deleting an account (Plan 5).

## Approaches to the Family page

| | What it is | Trade-off |
|---|---|---|
| **A. Round the table (chosen by Jonny, 24 Dec)** | Everyone keeps their place from setup. | The most character, and it carries on from setup. Less room for details, so names too long for a place, and large text, get a list. |
| B. A list | A row for each person under a strip of dishes. | Quicker to scan and the same for any family. Plainer. It is what A becomes when a place is too small. |

## The tabs

Week, Shop, Family and Recipes, in that order. A floating bar on an iPhone. On an iPad, a sidebar wherever the app's window is wider than 1024 points, which is any iPad on its side and a 13-inch one held upright. In a narrower window, a bar at the top, as there the system lays the sidebar over the page, where it hid two people and their allergies. A button in the bar brings the sidebar out. The app opens on Week. With "Your family was already set up" to say, it opens on Family.

Until they are built, three of them have a dish, a heading and a line:

| Tab | Dish | Heading | Line |
|---|---|---|---|
| Week | Traybake | "Your family is set up" | "Weekly plans arrive in the next build." |
| Shop | Sandwich | "Nothing to buy yet" | "Your shopping list arrives with weekly plans." |
| Recipes | Porridge | "No recipes yet" | "They arrive in a later build." |

## The Family page

"Family" at the top left, a menu at the top right, everyone in the seat they had in setup, and a sheet at the bottom with "Invite another adult" and "You'll be able to change your family's details in a later version."

Under each plate:

1. Their name.
2. Who they are: "You, teen or adult", "Teen or adult, vegetarian", "Age 4 to 6".
3. A label. **Every allergy by name**, with the warning sign, on as many lines as it takes: "Gluten, dairy, egg". Never a number, as setup's table has. With none, "No allergies" in full.

Places aren't buttons yet. VoiceOver reads each as one thing: "Leo, age 4 to 6, allergies: nuts".

**Big families, long names, large text.** As in setup: from five, three across round the dish, and the page scrolls. When a word is too wide for a place, or at the accessibility text sizes, everyone is in the list instead, under a strip of dishes.

**iPad.** The table fills the page beside the sidebar, or under the bar at the top, with the sheet as a card under it.

**When it is read.** Each time the page comes up, when the app comes back to the front, and when it is pulled down. What was read last stays on screen meanwhile.

**Notes.** One at a time, between the title and the table, the first of these that applies:

| When | Note | Button |
|---|---|---|
| Someone has an allergy this version of the app doesn't know | "We couldn't read everyone's allergies." Their label says "Allergies not read" | "Try again" |
| Reading it again failed | "We couldn't check for changes." | "Try again" |
| The signed-in adult is linked to nobody, and an adult is there to choose | "Which of these is you?" | "Choose" |

If it could not be read at all, there is no table: the sheet says "We couldn't read your family", why, and "Try again".

**Choose** opens "Which of these is you?" on a sheet with the adults to tap. Tapping one links them and closes it.

## Inviting another adult

A sheet from the bottom.

- **Opening it never makes a code.** Making one stops the last from working, and that one may be in a partner's messages already. It shows the code that works now, whichever adult made it. This needs a small new function on the server, `current_invite`, as the app can't read invites.
- With no code: "They'll get the same plan and list, and can change things too. We'll make a code for you to send them." and "Make a code".
- With one: the code in large letters, "K7M 2PQ", with a copy button that says "Copied" for a moment. "This code works until Thursday 31 December, for one person." Then "Send invite", and under it "Make a new code", with "That stops the old one working."
- "Send invite" opens the phone's own share sheet with:

> Join our household on Meal Planner with the code K7M2PQ. It works until Thursday 31 December.
>
> If you have the app, this link opens it: mealplanner://join/K7M2PQ

## Signing out and leaving

The menu has "Sign out" and, in red, "Leave household". Each asks first.

| | Title | Words | Buttons |
|---|---|---|---|
| Sign out | "Sign out of Meal Planner on this device?" | "Your family stays saved. Sign in again to see it." | "Sign out", "Cancel" |
| Leave, the only adult | "Leave this household?" | "You're the only adult in it, so everything saved here will be deleted for good." | "Leave and delete" in red, "Cancel" |
| Leave, with others in it | "Leave this household?" | "The other adults keep the plan and the list. You'll need a new code to come back." | "Leave" in red, "Cancel" |
| Leave, when that can't be read | "Leave this household?" | "If you're the only adult in it, everything saved here will be deleted for good." | "Leave" in red, "Cancel" |

How many adults there are is read when "Leave household" is tapped, not before. After leaving, the app is on "Set up your household". Signing out by choice says nothing afterwards: "You were signed out" is for when it happens by itself.

If either fails, an alert says so, "We couldn't sign you out" or "You're still in this household", with the reason and "OK".

## The way out of setup

Someone whose partner has a household already can tap "Start a new household" by mistake. Today they can't get back.

- **Setup's first step gets "Back"**, where the other steps have it. So does the first screen of all, on their own details. It isn't there on anyone's details opened later, where "Done" is the way out.
- It asks: "Go back to the start?" "The answers you've given so far will be cleared." "Clear and go back" in red, and "Keep going".
- It takes them out of the household, clears the answers on the phone, allergies included, and shows "Set up your household". No notice follows, as they chose it. If it fails, nothing is cleared, and an alert says "We couldn't go back" with the reason.
- **"Set up your household" gets "Wrong account? Sign out"** at the foot. It doesn't ask, as there is nothing to lose. That is also the way to sign out from setup: Back, then Sign out.

## Put right in setup

- **"This is me" comes back.** Someone marked as me who is given a child's age and then an adult's again is me again, unless someone else has been chosen or it was turned off by hand.
- **After a failed save the household is read again** when the reason was being signed out or something unexpected, so the app moves to the right screen and the same message can't come back for ever.

## For any screen

Dark mode, the largest text, the smallest iPhone, an iPad both ways up and in a narrow window, VoiceOver and Reduce Motion, as for setup. Nothing under the floating bar can't be scrolled clear of it.

## Settled without asking

- The Family page's plates can't be tapped until there is something to change.
- What someone won't eat isn't on the page. It comes with changing details, in Plan 5.
- "Which of these is you?" can be left for later as often as they like.
- Sign out isn't on the "Which of these is you?" screen after joining. "I'm not on the list" leads on to the tabs, where it is.
- "Your family was already set up" is still said even when what was saved is the same as what was just given. Comparing them is left for Plan 5.
- The link in an invite only works for someone with the app. A web link that works for anyone needs a domain, so it comes with the real name.
