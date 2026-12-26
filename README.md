# Family Meal Planner (prototype)

A web app that plans a family's meals and snacks for the week from each person's profile, then builds a shopping list that fits a weekly budget.

- The app is `index.html`. No build step, no server.
- It installs to a phone's home screen and works offline (`manifest.webmanifest`, `sw.js`, `icons/`, `fonts/`).
- Data is saved on the device (localStorage). Nothing is sent anywhere, except the optional AI setup chat, which only runs when the page is hosted as a Claude artifact.
- Prices: real products and prices for Tesco, Sainsbury's, Asda, Aldi and Morrisons (44 of 60 ingredients so far). The default is the cheapest per kg/litre/item at the family's usual shop; the app suggests, never swaps, when another shop is cheaper. Other ingredients and other shops use rough estimates that can be edited.

## Run it
Turn on GitHub Pages (Settings > Pages > Deploy from branch > main / root). The app is then at
https://jonnyseager.github.io/family-meal-planner/

Offline mode and "Add to home screen" need https, so use the Pages link rather than opening the file directly.

## Recipe import
Recipes → Add a recipe accepts a web link or pasted text. Links go through a small Supabase Edge Function
(`supabase/functions/recipe-import`, project `family-meal-planner`) that reads the page's standard recipe data and
returns only the recipe. It stores nothing. Some sites (Tesco, Asda and others) block it; pasting the text works for those.
Unmatched ingredients can be created on the spot, and every recipe has an allergy check so nothing unmatched slips past it.

## Publishing an update
Change `VERSION` in `sw.js` (e.g. `fmp-v2` to `fmp-v3`) whenever you push, so phones that installed the app pick up the new version.

## Status
Prototype for testing with family friends. See the PRD in Notion for scope and decisions.

Fonts: Inter and Rubik, both under the SIL Open Font License.

## Supermarket products

Data comes from the Apify actor `yappman/uk-supermarket-price-scraper`, run by the admin-only Edge Function
`supabase/functions/products-refresh` (header `x-admin-key`, checked against a hash in `admin_keys`; the Apify token is
the `APIFY_TOKEN` function secret). Refresh is manual, one POST per step:

1. `{"action":"start","max":5}` starts runs for ingredients with no run since `since` (free Apify plan: 5 at a time, about $0.13 each).
2. `{"action":"poll"}` then `{"action":"ingest"}` once runs finish.
3. `{"action":"classify"}` applies the per-ingredient filters in `ing_rules` (include/exclude patterns, unit, pack size) and marks plain matches `ok`.
4. `{"action":"images","max":80}` until `left` is 0. Photos are copied to the public `products` storage bucket.

The app reads everything in one call to the public `catalog()` database function and keeps a copy for offline use.
The Claude artifact can't reach Supabase, so it stays on estimates.

## Backend (for the iOS app)

The native app's data lives in the same Supabase project (London region). The web concept above is untouched.

- **Tables:** households, members, household_users, household_invites, ingredients, ingredient_overrides, recipes, hidden_recipes, product_picks, plans, list_state. Row-level security keeps each household to itself. The 60 built-in ingredients and 44 recipes are global rows.
- **Database functions:** `my_household`, `create_household`, `finish_setup` (saves the family's answers, once), `current_invite` (the code that works now, if there is one), `create_invite` (6-character code, 7 days, stops the one before), `join_household`, `leave_household`. A household and all its data go when its last adult leaves.
- **`plan` function:** `generate`, `set_slot`, `split`, `refresh_list`. The planner runs on the server and every saved plan is checked against allergies and diets first. Apps can only read plans. Each write carries a version, so two phones can't overwrite each other.
- **`delete-account` function:** leaves the household, then deletes the account.
- **Live sync:** `plans` and `list_state` are on realtime. Plans are marked stale when members, budget, shop, eating together, hidden or custom recipes, or price overrides change.
- **Tests:** `deno test supabase/functions/` (planner and plan function). `supabase/tests/*.sql` run against a branch database and roll back.
