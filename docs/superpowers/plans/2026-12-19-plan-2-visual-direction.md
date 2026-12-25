# Plan 2: Visual Direction Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce an approved photo for each of the 44 built-in recipes, stored in Supabase. Then produce approved high-fidelity mockups and design tokens, which the iOS screens (Plans 3 to 6) are built from.

**Architecture:** Photos are made by hand in the Gemini app (Jonny's Pro plan) from prompts this plan generates, then saved to one Google Drive folder. An admin-key edge function, `recipe-photo`, copies each file from a temporary link-shared Drive URL into a public storage bucket under a versioned path. Each photo stays pending until Jonny's sister approves it on a private review page. Only then is `recipes.image_path` set. Mockups are HTML published as private Claude artifacts, built on the approved photos and the existing catalogue product photos.

**Tech Stack:** Deno (scripts, edge function, tests), Supabase Storage and Edge Functions, Google Drive connector (file IDs only), Claude artifacts, HTML/CSS.

**Spec:** `docs/superpowers/specs/2026-12-19-native-ios-app-design.md` (§6 Visual direction, §9 Delivery order)

## Global Constraints

- Brand palette: Deep Pantry Green `#1E3F2E`, Terracotta `#D4652A`, Warm Oat, Soft Linen, Espresso Charcoal, plus the per-person `PAL` colours.
- Type: SF Pro for UI text (Dynamic Type). Rubik, or a stronger display face, for headings.
- Liquid Glass for navigation and controls only. Content sits on warm solid surfaces, never glass on glass.
- A photo shows only food in its recipe's `items`. No extra garnish, no nuts or seeds unless listed, no text, logos, hands, faces or packaging.
- One photo style across all 44 recipes: one prompt template plus one approved reference image.
- Production database or storage changes need Jonny's explicit "proceed" each time.
- The Drive folder is link-shared only while photos are being copied. It is unshared straight afterwards.
- No spending of credits. The Gemini app is covered by Jonny's existing plan.
- Copy rules: no em dashes, short copy, UK English.
- No model identifiers in repo files.

## Review Focus

1. **A photo shows an allergen the recipe doesn't contain**, such as nuts sprinkled on a nut-free dish. Parents would read it as unsafe, or as a lie. Prompts must name every ingredient and forbid extras (Task 2 test). The review checklist puts this first (Task 4).
2. **A Drive file is named wrongly**, for example `Gemini_Generated_Image_x.png`, or two files share a recipe id. Upload must report unmatched and duplicate files and upload nothing until they are resolved (Task 3 test).
3. **A redone photo still shows the old image** because of CDN or app caching. Every upload gets a new versioned path, never an overwrite (Task 3 test).
4. **A very large PNG from Gemini** (several MB) slows the app on mobile data. The function rejects files over 8 MB, and the app requests resized images through Supabase image transforms (Task 3 test; noted for Plan 3).
5. **Terracotta or oat text fails contrast in dark mode.** Each token pair must reach 4.5:1 for text and 3:1 for large text and icons, in both modes (Task 6 test).

---

### Task 1: Photo style round

**Files:**
- Create: `design/photos/style.md` (the style brief and the prompt template, with `{dish}` and `{ingredients}` slots)
- Create: `design/photos/style-round.md` (12 prompts: 3 styles × 4 test dishes)

**Interfaces:**
- Produces: the template in `style.md` under the heading `## Template`, used by Task 2. Also the chosen style's reference image, saved in Drive as `reference.png`.

- [ ] **Step 1: Write `style.md`.** Three candidate styles, each fixing the same five things: surface, light, angle, plate and props, and colour grade. All three are landscape 4:3 and leave a centre-safe crop for square and 16:9 cards.
  - A "Warm kitchen table": oak or linen, soft window light from the left, 45°, matte stoneware.
  - B "Overhead pantry": flat lay at 90°, Soft Linen cloth, terracotta and green ceramics.
  - C "Moody close-up": Espresso Charcoal slate, low side light, close 30° crop.
- [ ] **Step 2: Write `style-round.md`.** One prompt per style for each of 4 test dishes that cover the range: `b1` Porridge with banana (breakfast), one sandwich lunch, one pasta dinner and one tray-bake dinner (pick ids from the seed). Number them 1 to 12 and give a save-as name such as `style-A-b1.png`.
- [ ] **Step 3: Jonny makes the 12 images.** Use a fresh Gemini chat per style and save them to the Drive folder `Meal planner photos/style-round`. Wait for him.
- [ ] **Step 4: Publish a contact sheet** as a private artifact (call `guide` with intent `design` first): a grid of the 12 images with style letters. Check it on screen. Jonny and his sister pick one style.
- [ ] **Step 5: Record the choice** in `style.md` under `## Chosen`, with the reference image's Drive file name. Commit.

```bash
git add design/photos/ && git commit -m "Plan 2: photo style brief and chosen style"
```

### Task 2: Prompt list for the 44 recipes

**Files:**
- Create: `design/photos/build-prompts.ts`
- Create: `design/photos/build-prompts_test.ts`
- Generated: `design/photos/prompts.md`

**Interfaces:**
- Consumes: `## Template` from `design/photos/style.md`, and the recipe and ingredient rows parsed from `supabase/migrations/20261219000200_seed_builtin.sql`.
- Produces: `buildPrompts(seedSql: string, template: string): PhotoPrompt[]`, where `PhotoPrompt = { id: string; name: string; meal: string; fileName: string; ingredients: string[]; prompt: string }`, plus `fileName = \`${id}.png\``. Task 3 uses `fileName` for matching.

- [ ] **Step 1: Write the failing tests** in `build-prompts_test.ts`:
  - `returns 44 prompts with unique ids and file names`
  - `each prompt names every ingredient of its recipe`: for `b1` it contains "Oats", "Milk" and "Bananas", using the ingredient `name` column.
  - `each prompt forbids extras`: contains "Show only these ingredients" and "No text, logos, hands or packaging".
  - `a recipe without nuts says no nuts or seeds`: for any recipe whose items have no `nuts` or `sesame` tag, the prompt contains "No nuts or seeds".
  - `a recipe with nuts does not forbid them`.
- [ ] **Step 2: Run them and see them fail.** `/opt/node22/bin/deno test design/photos/` fails with "buildPrompts not found".
- [ ] **Step 3: Implement `buildPrompts`.** Parse the two `insert` statements with a regex over the `$s$…$s$` tuples, the same format as `scripts/extract-seed.mjs` writes. The `main` block writes `prompts.md`: one numbered section per recipe, grouped by meal, with the save-as name in bold above the prompt. Add the line "Attach reference.png and say: match this photo's surface, light, angle and plate."
- [ ] **Step 4: Run the tests and see them pass.** Then run `/opt/node22/bin/deno run --allow-read --allow-write design/photos/build-prompts.ts` and confirm `prompts.md` has 44 sections.
- [ ] **Step 5: Jonny makes the 44 images** in the Gemini app. He uses one chat per meal type, attaches `reference.png`, and saves each image as its file name into `Meal planner photos/recipes`. Wait for him.
- [ ] **Step 6: Commit.**

```bash
git add design/photos/ && git commit -m "Plan 2: generated photo prompts for built-in recipes"
```

### Task 3: Storage bucket and `recipe-photo` function

**Files:**
- Create: `supabase/migrations/20261219000600_recipe_photos.sql`
- Create: `supabase/functions/recipe-photo/handlers.ts`
- Create: `supabase/functions/recipe-photo/index.ts`
- Test: `supabase/functions/recipe-photo/recipe_photo_test.ts`
- Create: `design/photos/match-files.ts` and `design/photos/match-files_test.ts`

**Interfaces:**
- Consumes: `PhotoPrompt.fileName` (Task 2) and the `admin_keys` sha256 pattern from `supabase/functions/products-refresh/index.ts`.
- Produces:
  - The bucket `recipe-photos`: public read, 8 MB limit, `image/png`, `image/jpeg` and `image/webp` only.
  - `POST /recipe-photo` with header `x-admin-key` and JSON `{ action: "upload", recipe_id, source_url }` returns `{ path: "pending/<id>-<n>.<ext>" }`.
  - `POST /recipe-photo` with `{ action: "approve", recipe_id, path }` sets `recipes.image_path = path` and returns `{ image_path }`.
  - `matchFiles(files: {id: string; name: string}[], prompts: PhotoPrompt[]): { matched: {recipe_id: string; file_id: string}[]; unmatched: string[]; duplicates: string[]; missing: string[] }`

- [ ] **Step 1: Write the failing tests.** The handlers take injected `db`, `storage` and `fetch` fakes, the same way as `plan/handlers.ts`.
  - `no or wrong admin key returns 401`
  - `unknown recipe returns 404`
  - `household recipe returns 403` (only built-in recipes, `household_id is null`)
  - `non-image content-type returns 415`
  - `body over 8 MB returns 413`
  - `second upload of the same recipe gets a new path`: `pending/b1-1.png`, then `pending/b1-2.png`, and never overwrites.
  - `approve sets image_path only for a path under pending/<id>-`. Any other path returns 400.
  - `matchFiles`: `b1.png` matches. `Gemini_Generated_Image_x.png` is unmatched. Two `b1.png` files are a duplicate. A recipe with no file is missing.
- [ ] **Step 2: Run them and see them fail.** `/opt/node22/bin/deno test supabase/functions/recipe-photo/ design/photos/` fails.
- [ ] **Step 3: Implement.**
  - The migration inserts into `storage.buckets` and adds a public select policy on `storage.objects` for `bucket_id = 'recipe-photos'`.
  - The handler picks `n` by listing `pending/` with prefix `<id>-`.
  - `index.ts` wires the real clients and the service role.
  - `match-files.ts` is a pure function.
- [ ] **Step 4: Run the tests and see them pass.** All recipe-photo, match-files and existing tests pass (58 existing plus the new ones).
- [ ] **Step 5: Commit.**

```bash
git add supabase/ design/photos/ && git commit -m "Plan 2: recipe-photo function and recipe-photos bucket"
```

- [ ] **Step 6: Production. Ask Jonny for "proceed" first.** Apply the migration and deploy `recipe-photo` (verify_jwt false; the admin key is the guard). He generates a new admin key in the Supabase SQL editor and inserts only its sha256 hash. The key itself never enters chat; it goes into the session through `request_credential` for host `bzgjdldjfyrcyeudonvs.supabase.co`, header `x-admin-key`. Verify: no key returns 401, and the bucket exists.
- [ ] **Step 7: Copy the photos.**
  1. Jonny link-shares `Meal planner photos/recipes` (view only).
  2. List its file IDs with the Drive connector. File bytes never pass through chat.
  3. Run `matchFiles`. If anything is unmatched, duplicated or missing, stop and ask Jonny to fix the names.
  4. Call `upload` for each match with `source_url = https://drive.google.com/uc?export=download&id=<file_id>`.
  5. Jonny unshares the folder.
  6. Verify: 44 objects under `pending/`, and `image_path` is still null for all 44.

### Task 4: Sister's review page

**Files:**
- Create: `design/photos/review.html` (published as a private artifact)
- Create: `design/photos/status.json` (recipe id → `approved` | `redo`, path, note)

**Interfaces:**
- Consumes: the pending paths from Task 3 (public URL `https://bzgjdldjfyrcyeudonvs.supabase.co/storage/v1/object/public/recipe-photos/<path>`) and `PhotoPrompt.ingredients`.
- Produces: the `status.json` decisions, which drive `approve` calls and redo prompts.

- [ ] **Step 1: Choose storage.** Call `describe_capabilities` for an artifact that keeps data between visits. If it can, the page saves decisions there and I read them with `db_list`. If not, the page builds a copyable summary for her to paste back to Jonny.
- [ ] **Step 2: Build the page.** One card per recipe: the photo, the name and the ingredient list. Above every card, the checklist:
  1. "Is anything on the plate that isn't in the list?"
  2. "Does it look like the real dish?"
  3. "Any text, hands or packaging?"
  4. "Does it match the others?"

  Each card has Approve and Redo buttons and an optional note, plus a progress count ("31 of 44 done"). Check it at phone width.
- [ ] **Step 3: Publish privately and give Jonny the link to share.** Sharing is his action; this server cannot share.
- [ ] **Step 4: Process the decisions.**
  - For each `approved` photo, call `approve` (production writes under Task 3's "proceed", limited to `image_path` on built-in recipes).
  - For each `redo`, add a line to `design/photos/redo.md` with the original prompt plus her note. Jonny regenerates those, then repeat Task 3 Step 7 and this step for just those files.
- [ ] **Step 5: Verify and commit.** 44 of 44 built-in recipes have a non-null `image_path`, and each URL returns 200 with an image content-type. Commit `status.json`.

### Task 5: Mockup directions

**Files:**
- Create: `design/mockups/direction-a.html` and `design/mockups/direction-b.html`

**Interfaces:**
- Consumes: the approved photo URLs (Task 4), catalogue product images from the public `products` bucket, the spec §6 palette, and the concept's ideas in `index.html`: the 7-day strip, coloured initials, leftovers in words, and the budget on Week and Shop only.
- Produces: one chosen direction, recorded in Task 6.

- [ ] **Step 1: Read the guides.** Call `guide` with intent `design`, then the topics `design` and `pages`.
- [ ] **Step 2: Build two directions of the iPhone Week screen.** Show a real household: 2 adults and 2 children, one allergy, with `PAL` initials.
  - A "Calm": photos as large rounded cards on Soft Linen, Rubik headings, glass tab bar.
  - B "Bold": full-bleed photos with a gradient scrim, a stronger display face, Deep Pantry Green header.

  Both include the 7-day strip, three meal slots with photos, who-eats-what initials, a leftovers line and the budget meter. Light and dark mode side by side, in a 393×852 iPhone frame.
- [ ] **Step 3: Check them** with a Playwright screenshot at 1× and fix anything that's clipped or overlapping. Publish both as private artifacts.
- [ ] **Step 4: Jonny picks A, B, or a mix with notes.** Wait for him. Commit both files.

### Task 6: Full mockup set and design tokens

**Files:**
- Create: `design/mockups/iphone-week.html`, `iphone-shop.html`, `iphone-recipe.html`, `ipad-week.html`, `ipad-shop.html`, `ipad-recipe.html`
- Create: `design/tokens.json`
- Create: `design/check-contrast.ts` and `design/check-contrast_test.ts`
- Modify: the spec's §6, to record the chosen photo style and direction.

**Interfaces:**
- Produces: `design/tokens.json`, which Plan 3 turns into SwiftUI colour and type assets:

```json
{ "color": { "<name>": { "light": "#RRGGBB", "dark": "#RRGGBB" } },
  "pairs": [ { "fg": "<name>", "bg": "<name>", "use": "text" | "large" } ],
  "type": { "<style>": { "font": "SF Pro" | "<display face>", "size": 17, "weight": 400 } },
  "radius": { "card": 20, "chip": 12 }, "space": [4, 8, 12, 16, 24, 32] }
```

- [ ] **Step 1: Write the failing tests** in `check-contrast_test.ts`:
  - `contrast of #000000 on #FFFFFF is 21`
  - `every text pair reaches 4.5 in light and dark`
  - `every large pair reaches 3`
  - `every color has both light and dark`
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement.** `contrastRatio(a: string, b: string): number` uses WCAG relative luminance. The `main` block checks `tokens.json`. Write `tokens.json` from the chosen direction, tuning dark mode values until every pair passes.
- [ ] **Step 4: Run the tests and see them pass.** `/opt/node22/bin/deno test design/` passes.
- [ ] **Step 5: Build the six mockups.** Use the tokens as CSS variables and real recipe photos and product images.
  - iPhone Shop: aisles, ticked items, product photos, the budget meter.
  - iPhone Recipe: a photo hero that carries over from the meal card, ingredients scaled to the household, the method.
  - iPad: a sidebar (Week, Shop, Family, Recipes, Prices). Week shows 7 day columns. Shop has two columns with product detail.

  Add annotations for the motion moments in §6 (the plan assembling, the meter spring, ticks flying to the basket, the matched-geometry transition). Screenshot-check each one, then publish them together as one private artifact.
- [ ] **Step 6: Jonny approves, or gives notes.** Make changes until he approves. Then record the photo style, the direction and the tokens path in spec §6, and commit.

```bash
git add design/ docs/superpowers/specs/ && git commit -m "Plan 2: approved mockups and design tokens"
```

## Amendment, 20 Dec 2026: photos paused

- Generation route changed from the Gemini app via Drive to the Gemini API from this environment (key held as a network secret for generativelanguage.googleapis.com). `recipe-photo` v2 takes `image_b64` (type sniffed from the bytes), deployed to production.
- The key's Google project is on the free tier, which allows 0 image generations. Jonny chose to pause the photo set rather than turn on billing. Nothing was spent.
- Done so far: style B chosen; b1, l1, d1, d2 exist as `pending/<id>-2.jpg`. 40 remaining prompts are in `design/photos/prompts.md`; the generator script is to be added to `design/photos/` when photos resume.
- Task 4 (sister review page) waits for the photo set. Tasks 5 and 6 can use the four style B photos plus placeholders.
- The Plan 2 admin key row in `admin_keys` stays until photos are finished.

## Amendment, 25 Dec 2026: photos finished

- Jonny made the last 40 in the Gemini app. Each was looked at against its recipe's ingredients. Jonny and Jonny's sister approved all 44 on 25 Dec, on a private page that shows them trimmed to 4:3.
- The last 13 to be made came out 16:9, so every photo is cut to the middle 4:3 before it is uploaded. No plate is touched.
- The built-in grapes recipe now says to cut them lengthways into quarters for under-fives (`20261225000100_grapes_safety_line.sql`), on `ios-dev` and production.
- All 44 were uploaded with `recipe-photo` on 25 Dec, first to `ios-dev`, then to production with Jonny's "proceed". Every recipe's `image_path` points at its own photo, and every photo was fetched back from the public address and matched byte for byte. The temporary admin key used for it was deleted from both, and both now refuse it.
- On `ios-dev`, the older tables (`admin_keys`, `ing_rules`, `products`, `product_runs`) give the server role no access, unlike production, so `recipe-photo` refuses every key there. Reading `admin_keys` was lent for the upload and taken back. `products-refresh` and anything else that reads those tables as the server role needs a proper grant on `ios-dev` before it is tested there (Plan 4).
- Production still holds the 12 style-round files (`pending/{b1,l1,d1,d2}-{1,2,3}.jpg`), which no recipe uses.
