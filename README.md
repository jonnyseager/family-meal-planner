# Family Meal Planner (prototype)

A web app that plans a family's meals and snacks for the week from each person's profile, then builds a shopping list that fits a weekly budget.

- The app is `index.html`. No build step, no server.
- It installs to a phone's home screen and works offline (`manifest.webmanifest`, `sw.js`, `icons/`, `fonts/`).
- Data is saved on the device (localStorage). Nothing is sent anywhere, except the optional AI setup chat, which only runs when the page is hosted as a Claude artifact.
- Prices are rough UK own-label estimates and can be edited in the app.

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
