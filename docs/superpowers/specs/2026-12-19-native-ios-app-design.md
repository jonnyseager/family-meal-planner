# Family Meal Planner: native iOS app (iPhone and iPad)

Status: final draft for Jonny's sign-off. No code until it's signed off.
Date: 19 Dec 2026
Background: the Notion PRD "Family Meal Planner PRD (draft v0.1)" and its decision log. The web app in this repo (`index.html`) is the concept build.

## 1. Intent and why

The web build proved the concept: family profiles, a budget, a full week planned person by person, and one shopping list priced at real supermarkets. Now we're building the real product: a native iOS app for iPhone and iPad with first-class visuals. It replaces the web build. Android comes after iOS.

Decisions made in conversation (19 Dec 2026):
- The native app replaces the web version. Android is next, and the web build will not be maintained alongside.
- Jonny's sister (co-owner) has approved the move.
- There is a shared family account: the adults in a household sign in and see the same plan and shopping list.
- Build approach: SwiftUI for iOS, with the shared logic in Supabase so Android only has to rebuild the screens (see section 5).
- Unity was considered and rejected. It's a game engine and handles text input, accessibility and native iOS behaviour badly.

## 2. Goals

1. Everything the concept does, rebuilt natively. That covers per-person family profiles with weekly schedules, fixed items, allergies, dislikes and diet. It also covers:
   - shared versus individual meals, with splits
   - budget-driven week planning, with lock, swap and re-plan
   - one shopping list rounded to pack sizes and grouped by aisle, priced from real supermarket products, with "cheaper at another shop" hints and leftovers in words
   - the recipe library, with your own recipes and import from a link or pasted text
   - per-recipe allergy checks
   - editable prices and ingredients
2. A shared household. Two or more adults sign in to one household. Changes show up on every device within seconds, including ticking items off the shopping list in the shop.
3. A shopping list that works offline. The current plan, list and product photos are on the device, and ticks made offline sync when the signal comes back.
4. Phenomenal visuals: an app that feels made by a design studio, not a template. See section 6.
5. iPad as a first-class layout, not a stretched phone.
6. App Store ready: a privacy policy, privacy labels, account deletion, and compliance with Apple's review guidelines.

## 3. Non-goals (v1)

- Android. It's next, but the backend must not block it (see 5.2). Jonny confirmed on 24 Dec that it is wanted, to follow once the iPhone app is built.
- Payments and subscriptions. They're deferred, and pricing is still an open question in the PRD.
- Ordering straight into supermarket baskets, nutrition targets, pantry inventory, and splitting one shop across several supermarkets (same as the PRD).
- The AI setup chat (decided 19 Dec). Onboarding is tap-through only, and the AI comes later with its own privacy review.
- Keeping the web build alive. It stays at its GitHub Pages address until the app launches, gets no new features, and is then retired.
- Moving data out of the web build. No families use it yet.

## 4. Anti-goals: failure even if it technically works

- **An allergen gets through.** An allergen reaches someone's plan because of sync, offline edits, imported recipes or a server bug. Allergy rules are enforced on the server and checked again on the device before a plan is shown.
- **The app looks AI-made.** The decision log already flagged this once: identical rounded boxes, walls of explainer text, raw numbers.
- **It's overwhelming.** The decision log flagged this too: Jonny found v0 overwhelming. One idea per screen, progressive disclosure.
- **Being in the shop with no signal breaks the list.**
- **Two parents ticking the same list end up with different lists.**
- **Children's data leaves the UK/EU region or is used for anything beyond running the app.**

## 5. Approach

### 5.1 Approaches considered

| Approach | Trade-off | Outcome |
|---|---|---|
| A. SwiftUI app, Kotlin/Compose Android later, shared logic in Supabase | Best iOS feel and visuals (Liquid Glass, widgets, iPad layouts, Share Extension). Android screens are a second build. | **Picked by Jonny** |
| B. Expo (React Native), one codebase | One app on both platforms, and TypeScript is familiar. Lags behind Apple's newest UI, iPad layouts take more effort, and polish is around 85% of A. | Rejected: visuals come first |
| C. Flutter, one codebase | Great for custom visuals, but doesn't feel like iOS (scrolling, text fields, menus). | Rejected |
| D. Unity | A game engine. Weak at text input, accessibility and native iOS behaviour, and the app would be large. | Rejected |
| E. Wrap the web build (Capacitor) | Cheapest route. Jonny ruled it out: "the real deal", not a wrapper. It's also an App Store guideline 4.2 risk. | Rejected |

### 5.2 Shape of the system

**Supabase backend** (existing project `family-meal-planner`, London region):
- **Auth:** Sign in with Apple, plus an email one-time code. Apple requires Sign in with Apple once any third-party login is offered, and the email code covers people without Apple IDs on other devices later.
- **Postgres with row-level security per household.** Tables (names left to the builder) cover:
  - households and the adult users in them, plus household invites
  - members (the people being fed, including children, who never sign in)
  - recipes (built-in and the household's own) and ingredients (global catalogue plus household overrides and custom ones)
  - plans with their slots, locks and splits, and shopping-list state (ticks, chosen products, "already have")
- **Existing pieces, kept as they are:** the `catalog()` function, the product tables, the `products-refresh` function and the `recipe-import` function.
- **Planner as an Edge Function (TypeScript).** It's a port of the concept's planner in `index.html`: `buildSlots`, `options`/`compat`, `shop`, `score` and the simulated-annealing `generate`. It's already JavaScript, so it ports almost line for line. Running it on the server lets Android reuse it and keeps allergy enforcement in one place.
- **Shopping list maths** (pack rounding, totals, waste, "cheaper elsewhere") also lives server-side, in the same function or a sibling. It returns a ready-to-render list. The device can still re-total ticks offline.
- **Realtime:** Supabase Realtime pushes plan and list changes to every signed-in device in the household.

**iOS app:**
- SwiftUI, current Xcode SDK, minimum iOS 26 (needed for Liquid Glass). Builder's call: raise the minimum if something needs it, and say so.
- A local cache (SwiftData or similar; builder's call) holds the household, current plan, shopping list and product photos for offline use. Offline edits go into a queue and are sent on reconnect. Last write wins per field, except list ticks, which merge (a tick on either device stands).
- Making a new plan needs a connection. Viewing, swapping between already-loaded options and ticking the list work offline.
- **Share Extension:** "Share to Meal Planner" from Safari or any recipe site sends the link to the import flow.
- **Home Screen widget:** today's meals for the household, or for one chosen person.
- The Xcode project is generated from a text spec (XcodeGen or Tuist; builder's call), so it can be edited and reviewed outside Xcode.

### 5.3 Household and roles

- The first adult creates the household and goes through setup.
- They invite other adults with a share link or a 6-character code that expires after 7 days.
- All signed-in adults have equal rights. There are no admin/viewer roles in v1 (my call: families are small and trust each other).
- Members (people being fed) are separate from users (people who sign in). An adult who signs in is linked to their member profile.
- Leaving a household and deleting an account are both in the app. Deleting the last adult deletes the household and all its data.

## 6. Visual direction

Constraint from Jonny: "phenomenal visuals" with the concept's ideas kept. My proposal, to be confirmed through a mockup round before any screens are built:

- **Brand palette kept from the concept:** Deep Pantry Green `#1E3F2E`, Terracotta `#D4652A`, Warm Oat, Soft Linen, Espresso Charcoal, plus the per-person colours in `PAL`. Fonts: SF Pro for UI text so Dynamic Type works. Rubik, or a stronger display face, for headings.
- **Liquid Glass** for navigation and controls (tab bar, toolbars, sheets). Content sits on warm, solid surfaces, not glass on glass.
- **Food photography is the hero.** Every meal shows a photo: imported recipes bring theirs. The 44 built-in recipes get AI-generated photos in one consistent style, each approved by Jonny's sister (decided 19 Dec). The photo set is produced before the mockup round so the mockups use real images. Product photos from the catalogue already exist for the shopping list.
- **Motion:**
  - the plan "assembles" when generated, with meals dropping into slots day by day
  - the budget meter fills with a spring
  - a ticked item flies into a basket count
  - matched-geometry transitions from a meal card to its recipe
  - haptics on tick, lock and swap
- **The concept's ideas kept:** a day at a time with a 7-day strip, coloured initials for each person, leftovers in words, the budget only on Week and Shop, and short copy.
- **iPad:**
  - a sidebar (Week, Shop, Family, Recipes, Prices)
  - Week shows all 7 days as columns, by person or for everyone
  - Shop is a two-column list with product detail
  - drag a recipe from the library onto a day to swap it in
  - landscape and Stage Manager supported
- Accessibility: Dynamic Type, VoiceOver labels, contrast checks in light and dark mode, and Reduce Motion respected. Brand colours are tuned for dark mode, not just inverted.

**Approved 20 Dec 2026:**
- Photo style B: an overhead flat lay on a soft linen cloth, with terracotta or deep green ceramics and bright, even light. The style sentence is in `design/photos/style.md`. All 44 were made by 25 Dec 2026 and approved that day by Jonny and Jonny's sister.
- Direction A, "Calm": photos in rounded cards on Soft Linen, Rubik headings, and a floating glass tab bar (a glass sidebar on iPad).
- Colours, type, radii and spacing are in `design/tokens.json`. `design/check-contrast.ts` checks every pair in light and dark mode.
- Mockups: `design/mockups/` and the canvas "Meal planner: mockups".

Before building screens: high-fidelity mockups of Week, Shop and a recipe on iPhone and iPad, published as private Claude artifacts for Jonny (and his sister) to react to. Screens get built once the direction is approved.

## 7. Screens (v1)

Navigation on iPhone is a tab bar: **Week, Shop, Family, Recipes.** "Prices" from the concept moves inside Shop (as product choice) and Settings (as an ingredient and price editor). That's my call, so there are fewer tabs and Prices was a power-user screen.

1. **Onboarding:** sign in, create or join a household, then the setup steps from the concept: people, lunches and snacks, which meals are eaten together, supermarket, budget. The final step confirms every allergy on screen.
2. **Week:**
   - the day strip with person filter and a whole-week view
   - meal cards with lock, swap (choose from compatible options) and split for one person
   - Re-plan keeps locked meals, and a stale banner appears when profiles change
3. **Shop:**
   - budget meter and verdict, then aisles, with product photo, pack count, price and leftovers in words
   - tick and "already have"
   - "Cheaper at Aldi by £0.30" hints, plus a whole-list saving line
   - Change product, and a share/print/copy list
   - live sync of ticks
4. **Recipe detail:** photo, time, ingredients scaled to the people it's planned for, method, and the allergy check.
5. **Recipes:** searchable library, own recipes, hide a recipe, and add via link, paste, Share Extension or manual entry. Unmatched ingredients can be created on the spot, with the required meat/fish/allergen tagging.
6. **Family:** each person's profile (name or nickname, age band, diet, allergies, dislikes, schedule per weekday, fixed items).
7. **Settings:** household members and invites, supermarket, budget, ingredient and price editor, privacy policy, delete account, and the "check packaging" allergy disclaimer.

## 8. Constraints

- **Build machine (decided 19 Dec):** Jonny's Mac with Xcode, attached to the build session through Remote Control. The builder runs `xcodebuild`, the simulator and screenshots directly. Each slice ends with a simulator build and screenshots, not with Jonny pulling the code.
- **App identity (decided 19 Dec):** a neutral working bundle ID for now (`uk.familymealplanner.app` family of IDs for the app, widget, Share Extension and App Group; builder's call within that). The brand name, the legal owner (individual or company, and data controller) and an email-sending domain must be settled before the first external TestFlight build.
- **Supabase (decided 19 Dec):** upgrade to the paid plan. Build against a branch or staging copy, never the live database directly. Daily backups on. A custom SMTP sender for email codes once the domain exists. The concept web build's `catalog()` must keep working until launch.
- **Apple Developer account:** Jonny has one. TestFlight is for testers, then the App Store.
- **Privacy:**
  - Allergies count as health data (UK GDPR special category).
  - Before the first external TestFlight build there must be a privacy policy, App Store privacy labels, in-app account deletion and minimal data (nicknames and age bands, no birthdates).
  - Data stays in the London Supabase region.
- **Allergy safety:** allergy rules are enforced in the planner function. The device re-checks every slot against member allergies before showing a plan and refuses to show a conflicting meal. The "always check packaging" wording stays.
- **Price data:** it comes from an unofficial scraper (an accepted risk, per the decision log). The app shows last-known prices with their date and falls back to estimates.
- **Jonny's time:** he runs World Pizza, Festfinder and Accordly. The plan must deliver in slices that each give something testable.

## 9. Delivery order (for the implementation plan to detail)

1. Backend: schema and row-level security, auth, the planner port with tests proving it matches the concept's output rules (especially allergies), and the shopping-list function.
2. Visual direction: mockups, then Jonny approves them.
3. iOS foundation: project, design system (colours, type, components, motion), auth, onboarding, household and invites.
4. Week and Shop, with offline cache and realtime sync.
5. Recipes, import and the Share Extension. Family. Settings.
6. iPad layouts, widget, accessibility pass.
7. Privacy policy, App Store assets, TestFlight to family testers.

## 10. Left to the builder

Table and column names, the local cache technology, the project generator, the internal module structure, the testing framework, the animation implementation details, and how the planner function is split. Any call that changes what a user sees or what data leaves the device goes back to Jonny.

## 11. Open questions

Resolved 19 Dec: photos (AI-generated, sister approves), AI setup chat (not in v1), Mac attached, Supabase paid plan, working bundle ID.

Still open, needed before the first external TestFlight build (not blocking the start):
1. App name. The shortlist was "Sorted for Tea" and "Feedfolk". Jonny and Jonny's sister are deciding in the week of 25 Dec.
2. Legal owner and data controller. Decided 25 Dec: Jonny and Jonny's sister own it, 50/50. Still open: whether they set up a company for it.
   This also sets how Android launches: a personal Google Play account opened now must run a closed test with at least 12 people for 14 days in a row before release ([Google's rule](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en), read 24 Dec 2026). Google's page puts that on personal accounts, not company ones.
3. A domain for the privacy policy page and the login-code emails.
