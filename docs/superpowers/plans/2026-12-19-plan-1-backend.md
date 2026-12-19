# Plan 1: Backend (shared household, planner on the server)

> **For agentic workers:** REQUIRED SUB-SKILL: use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Supabase backend the iOS app (and later Android) builds on. It covers shared households with invites, every family's data protected per household, and the concept's planner and shopping-list maths running as a server function with allergy rules enforced.

**Architecture:** Postgres tables with row-level security keyed on household membership. The concept planner (`index.html` lines 433–520: `index`, `compat`, `options`, `buildSlots`, `shop`, `score`, `generate`; and lines 402–431: `loadCat`, `pickAt`, `prodFor`, `eff`, `cheaper`) is ported into pure TypeScript modules with no Deno or Supabase imports, tested with `deno test`. One Edge Function, `plan`, loads a household's data with the caller's token, runs the planner, validates allergies and writes the plan and shopping list into one row that Realtime broadcasts.

**Tech stack:** Supabase (Postgres 17, Auth, Realtime, Edge Functions on Deno), TypeScript, `deno test`, SQL test scripts run through the Supabase MCP `execute_sql`.

**Spec:** `docs/superpowers/specs/2026-12-19-native-ios-app-design.md` (read sections 2, 4, 5.2, 5.3 and 8 before starting).

This is plan 1 of 7, matching spec section 9. Sign in with Apple and the email-code provider are set up in plan 3, where the bundle ID and Apple keys are created; this plan's tests create users directly. Plans 2 to 7 (visual direction, iOS foundation, Week and Shop, Recipes/Family/Settings, iPad and widget, privacy and TestFlight) are written once this one ships.

## Global constraints

- Project `family-meal-planner`, ref `bzgjdldjfyrcyeudonvs`, region eu-west-2 (London). All work happens on a Supabase **branch**. Production changes only when Task 8 merges, with Jonny's explicit "proceed".
- The concept web build must keep working until launch. `public.catalog()`, `products`, `ing_rules`, `product_runs`, `admin_keys` and the `products-refresh` and `recipe-import` functions stay unchanged.
- Children's data is minimal: first name or nickname, age band (`t` toddler 1–3 ×0.4, `y` 4–6 ×0.55, `c` 7–10 ×0.7, `o` 11–14 ×0.9, `a` teen or adult ×1). No birthdates.
- Allergens are exactly `gluten, dairy, egg, fish, nuts, sesame, soy`. Diet tags are `meat`, `fish`. Diet values are `all` and `veg`.
- Aisles in order: `Fruit & veg, Meat & fish, Dairy & eggs, Bakery, Cupboard, Frozen` (index 0–5).
- Meals: `breakfast, lunch, dinner, snack`. Days 0–6 run Monday to Sunday.
- Retailer keys: `tesco, sainsburys, asda, aldi, morrisons`.
- The allergy rule is absolute. No saved plan may contain a slot whose recipe carries an allergen of any person in that slot, or meat or fish for a `veg` person. A recipe that references an ingredient the planner can't find is treated as unsafe and never offered.
- Planner modules in `supabase/functions/_shared/planner/` import nothing from Deno, the network or Supabase, so a later Android or iOS port can reuse their tests as a specification.
- Commit messages end with the attribution lines in the session's system reminder.

## Review focus

1. **A recipe references an ingredient that no longer exists** (a custom ingredient deleted, or a typo in an import). It must not be offered, because its allergens are unknown. Test in Task 3.
2. **A person has no compatible recipe for a meal** (for example, allergic to gluten, dairy and egg). The slot comes back empty (`r: null`) without crashing, and is never filled with an unsafe recipe. Test in Task 5.
3. **Two parents edit the same plan at once.** The second write with an old `version` gets HTTP 409 and the current plan, and is never silently lost. Test in Task 6.
4. **An allergy is added after the plan was made.** The plan is marked stale, the conflicting slot is reported by `validatePlan`, and `set_slot` refuses to put an unsafe recipe into any slot. Tests in Tasks 5 and 7.
5. **Invite codes that are expired, already used, or used by someone already in a household** each give a distinct error and never move anyone between households. Test in Task 2.

---

## File structure

```
supabase/
  config.toml                                  (created by `supabase init`; project_id only)
  migrations/
    20261219000100_households.sql              Task 1  tables
    20261219000200_seed_builtin.sql            Task 1  generated: global ingredients + built-in recipes
    20261219000300_rls_and_rpcs.sql            Task 2  policies, membership RPCs, triggers
    20261219000400_plan_stale_realtime.sql     Task 7  stale triggers, realtime publication
  tests/
    rls_test.sql                               Task 2  raises on any failure
    stale_test.sql                             Task 7
  functions/
    _shared/planner/
      types.ts                                 Task 3  all shared types
      tags.ts      tags_test.ts                Task 3  recipe tags, compat, options
      slots.ts     slots_test.ts               Task 3  buildSlots
      catalog.ts   catalog_test.ts             Task 4  product choice, effective pack/price, cheaper elsewhere
      shop.ts      shop_test.ts                Task 4  shopping list
      generate.ts  generate_test.ts            Task 5  rng, score, generate, validatePlan
      fixtures.ts                              Task 3  sample family (concept `sample()`), seed data loader for tests
    plan/index.ts  plan_test.ts                Task 6  Edge Function
    delete-account/index.ts                    Task 7  Edge Function
scripts/
  extract-seed.mjs                             Task 1  reads ING0/REC0 from index.html, writes the seed migration + fixtures JSON
  seed.json                                    Task 1  generated: ingredients + recipes as JSON for tests
```

---

### Task 1: Branch, tooling, tables and seed data

**Files:**
- Create: `supabase/config.toml`, `supabase/migrations/20261219000100_households.sql`, `scripts/extract-seed.mjs`, `scripts/seed.json`, `supabase/migrations/20261219000200_seed_builtin.sql`

**Interfaces:**
- Produces (tables in `public`, all with RLS enabled and no policies yet):
  - `households(id uuid pk default gen_random_uuid(), name text not null, shop text, budget numeric not null default 70 check (budget >= 10), together jsonb not null default '{"breakfast":false,"lunch":false,"dinner":true}', splits jsonb not null default '{}', created_at timestamptz default now())`
  - `household_users(household_id uuid references households on delete cascade, user_id uuid references auth.users on delete cascade, member_id uuid null, joined_at timestamptz default now(), primary key (household_id, user_id), unique (user_id))`. One household per user in v1.
  - `household_invites(code text pk check (code ~ '^[A-HJ-NP-Z2-9]{6}$'), household_id uuid references households on delete cascade, created_by uuid, expires_at timestamptz not null default now() + interval '7 days', used_by uuid, used_at timestamptz)`
  - `members(id uuid pk default gen_random_uuid(), household_id uuid references households on delete cascade, name text not null, age text not null check (age in ('t','y','c','o','a')), diet text not null default 'all' check (diet in ('all','veg')), allergies text[] not null default '{}', dislikes text not null default '', sched jsonb not null, fixed jsonb not null, position int not null default 0)`. `sched` and `fixed` keep the concept's shapes: `sched = {breakfast:bool[7], lunch:bool[7], dinner:bool[7], snacks:int[7]}`, `fixed = {breakfast,lunch,dinner,snack: recipe id or ''}`. Add the FK `household_users.member_id references members on delete set null` after `members` exists.
  - `ingredients(id text pk, household_id uuid null references households on delete cascade, name text not null, unit text not null check (unit in ('','g','ml')), pack numeric not null check (pack > 0), price numeric not null check (price >= 0), aisle smallint not null check (aisle between 0 and 5), fresh bool not null default false, tags text[] not null default '{}', staple bool not null default false)`. `household_id is null` means global.
  - `ingredient_overrides(household_id uuid references households on delete cascade, ingredient_id text references ingredients on delete cascade, pack numeric, price numeric, primary key (household_id, ingredient_id))`
  - `recipes(id text pk, household_id uuid null references households on delete cascade, name text not null, meal text not null check (meal in ('breakfast','lunch','dinner','snack')), mins int not null default 0, items jsonb not null, method text not null default '', xtags text[] not null default '{}', image_path text, source_url text)`. `items` is `[[ingredient_id, qty_for_one_adult], ...]`.
  - `hidden_recipes(household_id uuid references households on delete cascade, recipe_id text references recipes on delete cascade, primary key (household_id, recipe_id))`
  - `product_picks(household_id uuid references households on delete cascade, ingredient_id text, product_key text not null, primary key (household_id, ingredient_id))`. `product_key` is `retailer|rid`.
  - `plans(household_id uuid pk references households on delete cascade, week_start date not null, slots jsonb not null, list jsonb not null, stale bool not null default false, version int not null default 1, generated_at timestamptz default now())`
  - `list_state(household_id uuid references households on delete cascade, ingredient_id text, ticked bool not null default false, have bool not null default false, updated_by uuid, updated_at timestamptz default now(), primary key (household_id, ingredient_id))`
- Produces: `scripts/seed.json` = `{ingredients: Ingredient[], recipes: Recipe[]}` using the shapes in Task 3's `types.ts`.

- [ ] **Step 1: Confirm Supabase is on a paid plan (Jonny upgrades in the dashboard: Organisation → Billing), then create the branch**

Call `mcp__Supabase__create_branch` for project `bzgjdldjfyrcyeudonvs`, name `ios-backend`. Confirm the cost with Jonny before calling. Record the branch's project ref; every later SQL and deploy step in this plan targets it, never `bzgjdldjfyrcyeudonvs`.
Expected: the branch is listed by `mcp__Supabase__list_branches` with status `ACTIVE_HEALTHY` or `FUNCTIONS_DEPLOYED`.

- [ ] **Step 2: Install Deno**

Run: `npm install -g deno && deno --version`
Expected: prints `deno 2.x`.

- [ ] **Step 3: Write `scripts/extract-seed.mjs`**

It reads `index.html`, extracts the `ING0` and `REC0` array literals (from `const ING0=[` and `const REC0=[` up to the matching `];`), and evaluates each with `new Function('return ' + text)()`. It maps them exactly as the concept's `defIngs` and `BUILTIN` do:
- ING0 row `[id,name,unit,pack,price,aisle,fresh,tags,staple]` becomes an ingredient.
- REC0 row `[id,name,meal,mins,'ing:qty ...',method]` becomes a recipe with `items: [[id, +qty]]` and `xtags: []`.

It writes `scripts/seed.json` and `supabase/migrations/20261219000200_seed_builtin.sql`. The SQL inserts with `household_id null`, uses dollar-quoted strings for text, and adds `on conflict (id) do nothing`.

- [ ] **Step 4: Run it and check the counts**

Run: `node scripts/extract-seed.mjs && node -e "const s=require('./scripts/seed.json');console.log(s.ingredients.length,s.recipes.length)"`
Expected: `60 44`, and the script also prints per-meal counts `breakfast 7, lunch 8, dinner 20, snack 9`.

- [ ] **Step 5: Write the tables migration and apply both migrations to the branch**

Apply with `mcp__Supabase__apply_migration` on the branch ref, using names `households` and `seed_builtin`.
Verify with `mcp__Supabase__execute_sql` on the branch: `select (select count(*) from ingredients where household_id is null) i, (select count(*) from recipes where household_id is null) r;`
Expected: the same counts as Step 4.

- [ ] **Step 6: Commit**

```bash
git add supabase/config.toml supabase/migrations scripts
git commit -m "Backend: household tables and built-in seed data"
```

---

### Task 2: Row-level security and household membership

**Files:**
- Create: `supabase/migrations/20261219000300_rls_and_rpcs.sql`, `supabase/tests/rls_test.sql`

**Interfaces:**
- Consumes: Task 1 tables.
- Produces:
  - `public.my_household() returns uuid`: security definer, stable. Returns the caller's `household_id` or null.
  - `public.create_household(p_name text) returns uuid`. Fails with `already_in_household` if the caller is already in one.
  - `public.create_invite() returns text`. Returns a 6-character code from the alphabet `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, valid for 7 days. Caller must be in a household.
  - `public.join_household(p_code text) returns uuid`. Errors (as `raise exception` with these exact messages): `invite_not_found`, `invite_expired`, `invite_used`, `already_in_household`. Marks the invite used.
  - `public.leave_household() returns void`. Deletes the caller's `household_users` row. A trigger on `household_users` delete removes the household when no users remain (that cascades all its data).
  - Policies: every household-scoped table allows select, insert, update and delete only where `household_id = my_household()`. `ingredients` and `recipes` also allow select where `household_id is null`. Writing global rows (`household_id is null`) is never allowed to `authenticated`. `households` allows select and update where `id = my_household()`, with no direct insert or delete (RPCs only). `household_invites` is reachable only through the RPCs.

- [ ] **Step 1: Write `supabase/tests/rls_test.sql`**

One `do $$ ... $$` block inside `begin; ... rollback;`. It:
- creates three users in `auth.users` (A, B, C)
- impersonates each with `set local role authenticated; select set_config('request.jwt.claims', json_build_object('sub', <uid>, 'role','authenticated')::text, true);`
- uses `assert` for each check below:

```sql
-- A creates a household; B joins with A's code; C cannot see it
assert (select count(*) from members) = 0;               -- as C after A added a member
assert (select count(*) from members) = 1;               -- as B
-- C cannot write into A's household
-- (insert members(household_id = A's) raises insufficient_privilege / new row violates RLS)
-- nobody can insert a global ingredient (household_id null)
-- join_household errors: wrong code -> 'invite_not_found'; used code -> 'invite_used';
--   code with expires_at in the past -> 'invite_expired'; B (already in) joining again -> 'already_in_household'
-- A and B both leave -> households row for A's household is gone, members gone
-- catalog() still returns jsonb with keys updated, rules, items
```

Each error check uses `begin ... exception when others then assert sqlerrm = '<message>'; end;` and fails if no error was raised.

- [ ] **Step 2: Run it on the branch to see it fail**

Run the file's contents with `mcp__Supabase__execute_sql` on the branch ref.
Expected: an error, because `create_household` does not exist yet.

- [ ] **Step 3: Write the migration with the functions, trigger and policies above, and apply it to the branch**

Mark the functions `security definer set search_path = public`. Grant execute to `authenticated` only. Revoke from `anon`.

- [ ] **Step 4: Run `rls_test.sql` again**

Expected: completes with no error.

- [ ] **Step 5: Run the advisors**

Run `mcp__Supabase__get_advisors` (type `security`) on the branch.
Expected: no new warnings for the tables or functions in this plan.

- [ ] **Step 6: Commit**

```bash
git add supabase/migrations/20261219000300_rls_and_rpcs.sql supabase/tests/rls_test.sql
git commit -m "Backend: household security, invites, leave and auto-delete"
```

---

### Task 3: Planner types, recipe safety and slots

**Files:**
- Create: `supabase/functions/_shared/planner/types.ts`, `tags.ts`, `tags_test.ts`, `slots.ts`, `slots_test.ts`, `fixtures.ts`

**Interfaces:**
- Produces in `types.ts`:

```ts
export type Meal = 'breakfast' | 'lunch' | 'dinner' | 'snack';
export type AgeBand = 't' | 'y' | 'c' | 'o' | 'a';
export interface Member { id: string; name: string; age: AgeBand; diet: 'all' | 'veg'; allergies: string[]; dislikes: string;
  sched: { breakfast: boolean[]; lunch: boolean[]; dinner: boolean[]; snacks: number[] };
  fixed: { breakfast: string; lunch: string; dinner: string; snack: string } }
export interface Ingredient { id: string; name: string; unit: '' | 'g' | 'ml'; pack: number; price: number; aisle: number;
  fresh: boolean; tags: string[]; staple: boolean }
export interface Recipe { id: string; name: string; meal: Meal; mins: number; items: [string, number][]; method: string; xtags: string[] }
export interface Slot { id: string; d: number; meal: Meal; who: string[]; p: number; r: string | null;
  locked: boolean; fixed: boolean; o: string[] }   // o = safe options, kept so swaps work offline
export interface Household { together: Record<'breakfast'|'lunch'|'dinner', boolean>; splits: Record<string, boolean>;
  budget: number; shop: string | null; hidden: string[] }
```

- Produces in `tags.ts`:
  - `AGE_MULT: Record<AgeBand, number>`
  - `recipeTags(r: Recipe, ings: Map<string, Ingredient>): Set<string> | null`. Returns null if any item's ingredient is missing (unsafe).
  - `compatible(r: Recipe, m: Member, ings): boolean`. Same rules as the concept's `compat`, and false when `recipeTags` is null.
  - `options(meal: Meal, who: Member[], recipes: Recipe[], ings, hidden: string[]): string[]`
- Produces in `slots.ts`: `buildSlots(members: Member[], recipes: Map<string, Recipe>, ings, hh: Household): Slot[]`. This ports the concept's `buildSlots` exactly, including the group-forming rule (a member joins the first group whose combined options are non-empty), fixed slots locked, per-split solo slots, and `p` as the sum of age multipliers.
- Produces in `fixtures.ts`: `sampleFamily(): { members: Member[]; hh: Household }` (the concept's `sample()`: Sam a, Alex a dislikes mushrooms, Mia c dislikes salmon, Leo y fixed breakfast `b1`, kids' lunches only at weekends, kids 2 snacks a day, adults 1 snack), plus `seed(): { ingredients: Ingredient[]; recipes: Recipe[] }` read from `scripts/seed.json`.

- [ ] **Step 1: Write the failing tests in `tags_test.ts`**

```ts
Deno.test('nut allergy excludes peanut butter toast', () => assertFalse(compatible(R('b6'), withAllergy(sam, 'nuts'), I)));
Deno.test('veg excludes meat and fish', () => { assertFalse(compatible(R('d1'), veg, I)); assertFalse(compatible(R('d14'), veg, I)); assert(compatible(R('d6'), veg, I)); });
Deno.test('dislike word matches recipe or ingredient name', () => assertFalse(compatible(R('d11'), alex /* mushrooms */, I)));
Deno.test('xtags count as allergens', () => assertFalse(compatible({ ...R('d6'), xtags: ['nuts'] }, withAllergy(sam, 'nuts'), I)));
Deno.test('recipe with unknown ingredient is never compatible', () =>
  assertFalse(compatible({ ...R('d6'), items: [['zzz', 1]] }, sam, I)));            // review focus 1
Deno.test('options respects hidden', () => assertFalse(options('dinner', [sam], recipes, I, ['d1']).includes('d1')));
```

- [ ] **Step 2: Write the failing tests in `slots_test.ts`**

```ts
Deno.test('sample family: Leo has a fixed, locked porridge every day', () => {
  const s = buildSlots(...); const leo = s.filter(x => x.meal === 'breakfast' && x.who[0] === leoId);
  assertEquals(leo.length, 7); assert(leo.every(x => x.fixed && x.locked && x.r === 'b1')); });
Deno.test('dinner is one shared slot per day when everyone is compatible', ...);  // 7 dinner slots, each with all 4 who
Deno.test('a split gives that person their own dinner slot', ...);                // splits['2-dinner-<miaId>'] = true -> day 2 has 2 dinner slots
Deno.test('snack count follows schedule', ...);                                   // kids 2/day + adults 1/day = 6 per day, 42 in all
Deno.test('portion weight p is the sum of age multipliers', ...);                 // shared dinner p = 1 + 1 + 0.7 + 0.55 = 3.25
Deno.test('kids get no weekday lunch slot', ...);
```

- [ ] **Step 3: Run them to see them fail**

Run: `deno test supabase/functions/_shared/planner/`
Expected: FAIL, modules not found.

- [ ] **Step 4: Implement `types.ts`, `tags.ts`, `slots.ts` and `fixtures.ts`, porting the concept code named in each interface**

- [ ] **Step 5: Run the tests**

Run: `deno test supabase/functions/_shared/planner/`
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add supabase/functions/_shared/planner
git commit -m "Planner port: types, recipe safety rules, slot building"
```

---

### Task 4: Product choice and shopping list

**Files:**
- Create: `supabase/functions/_shared/planner/catalog.ts`, `catalog_test.ts`, `shop.ts`, `shop_test.ts`

**Interfaces:**
- Consumes: `types.ts`.
- Produces in `catalog.ts`:
  - `interface Product { key: string; ing: string; retailer: string; name: string; qty: number; price: number; loyaltyPrice: number | null; promo: string | null; img: string | null; url: string | null; pk: number; pu: string }`
  - `parseCatalog(c: { updated: string; rules: Record<string, [string, number]>; items: unknown[][] }): Catalog`. Ports `loadCat`: skips rows without a rule, `qty <= 0` or `price <= 0`, and keeps `loyaltyPrice` only when it's lower than the price.
  - `pickAt(g: Ingredient, retailer: string, cat: Catalog): Product | null`. Cheapest per unit among packs between 0.4× and 2.5× the ingredient's pack. If none fit, cheapest overall.
  - `effective(g: Ingredient, cat: Catalog | null, shop: string | null, picks: Record<string, string>, override?: { pack?: number; price?: number }): { pack: number; price: number; product: Product | null }`. The order is: user pick, then pick at the usual shop, then override, then ingredient estimate.
  - `cheaperElsewhere(g, q: number, cost: number, cat, shop): { retailer: string; cost: number; save: number } | null`. Only when it saves more than £0.10.
  - `RETAILER: Record<string, string>` maps shop names to keys (`Tesco`→`tesco`, `Sainsbury's`→`sainsburys`, `Asda`→`asda`, `Aldi`→`aldi`, `Morrisons`→`morrisons`).
- Produces in `shop.ts`:
  - `interface ListLine { ingredientId: string; name: string; aisle: number; unit: string; qty: number; packs: number; cost: number; leftover: number; staple: boolean; product: Product | null; cheaper: { retailer: string; cost: number; save: number } | null }`
  - `buildList(slots: Slot[], recipes: Map<string, Recipe>, ings: Map<string, Ingredient>, eff: Map<string, { pack: number; price: number; product: Product | null }>, cat: Catalog | null, shop: string | null): { lines: ListLine[]; total: number; waste: number; kept: number; saving: number }`. This ports the concept's `shop`. Staples cost 0 and have no packs. `packs = max(1, ceil(q/pack - 1e-6))`. Waste adds up leftover value for fresh items, `kept` for non-fresh. `saving` is the sum of `cheaper.save`. Lines are sorted by aisle, then name.

- [ ] **Step 1: Write the failing tests**

```ts
// catalog_test.ts
Deno.test('pickAt prefers sensible pack sizes over a cheaper giant pack', ...);   // 1kg rice: a 5kg bag at a lower per-kg price loses to a 1kg bag
Deno.test('effective: user pick beats shop default beats override beats estimate', ...);
Deno.test('no catalog -> estimate pack and price', ...);
Deno.test('cheaperElsewhere ignores savings of 10p or less', ...);
// shop_test.ts
Deno.test('600g of rice from 1kg packs is 1 pack with 400g left', ...);
Deno.test('1.2kg of rice is 2 packs', ...);
Deno.test('staples cost nothing and are listed', ...);                            // oil, stock cubes
Deno.test('fresh leftovers count as waste, cupboard leftovers as kept', ...);
Deno.test('empty slots (r null) add nothing', ...);
```

- [ ] **Step 2: Run them to see them fail**

Run: `deno test supabase/functions/_shared/planner/`
Expected: the new tests fail.

- [ ] **Step 3: Implement `catalog.ts` and `shop.ts`**

- [ ] **Step 4: Run the tests**

Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/_shared/planner
git commit -m "Planner port: product choice and shopping list"
```

---

### Task 5: Optimiser and allergy validation

**Files:**
- Create: `supabase/functions/_shared/planner/generate.ts`, `generate_test.ts`

**Interfaces:**
- Consumes: Tasks 3 and 4.
- Produces:
  - `rng(seed: number): () => number`. Port the concept's mulberry32 `rng` exactly.
  - `generatePlan(input: { members: Member[]; recipes: Recipe[]; ings: Map<string, Ingredient>; eff: Map<string, {pack:number;price:number;product:Product|null}>; hh: Household; previous: Slot[] | null; seed: number }): Slot[]`. Ports `generate`:
    - Locked, non-fixed recipes from `previous` are kept when the slot id still exists and the recipe is still in that slot's options.
    - The random taste weights are `rnd() * 1.2`.
    - `N = min(7000, 180 * free.length)`, temperature `2.5 * (1 - it/N) + 0.03`.
    - Score uses the concept's `score`: `max(0, total - budget) * 25 + total * 0.2 + waste * 0.6 + repetition penalty + taste`, with meal weights `breakfast .6, lunch 1.5, dinner 4, snack .25`, and the same repetition keys.
    - Every slot gets `o` (its safe options).
  - `validatePlan(slots: Slot[], members: Map<string, Member>, recipes: Map<string, Recipe>, ings: Map<string, Ingredient>): { slotId: string; memberId: string; reason: 'allergen' | 'diet' | 'unknown_recipe' | 'unsafe_recipe' }[]`. `dislikes` are not violations.

- [ ] **Step 1: Write the failing tests**

```ts
Deno.test('same seed, same plan', ...);
Deno.test('every slot filled for the sample family', ...);
Deno.test('allergy fuzz: 200 seeds, random allergy sets, validatePlan is always empty', ...);   // anti-goal 1
Deno.test('no compatible recipe leaves the slot empty, never unsafe', ...);                    // review focus 2: member allergic to gluten, dairy, egg -> breakfast slots r === null or safe
Deno.test('locked slots survive a re-plan', ...);
Deno.test('a locked recipe that became unsafe is dropped, not kept', ...);
Deno.test('optimiser beats random: final score <= starting score', ...);
Deno.test('validatePlan flags a slot after an allergy is added', ...);                         // review focus 4
Deno.test('fixed items are kept even if hidden', ...);
```

- [ ] **Step 2: Run them to see them fail**

Expected: FAIL.

- [ ] **Step 3: Implement `generate.ts`**

- [ ] **Step 4: Run all planner tests, including timing**

Run: `deno test supabase/functions/_shared/planner/`
Expected: all pass. The allergy fuzz test also asserts that one `generatePlan` for the sample family runs in under 1500 ms.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/_shared/planner
git commit -m "Planner port: optimiser and allergy validation"
```

---

### Task 6: The `plan` Edge Function

**Files:**
- Create: `supabase/functions/plan/index.ts`, `supabase/functions/plan/plan_test.ts`, `supabase/functions/plan/handlers.ts`

**Interfaces:**
- Consumes: the planner modules, the tables from Task 1, and `my_household()`.
- Produces an HTTP API. `POST /functions/v1/plan` with `Authorization: Bearer <user JWT>` and JSON body:
  - `{ "action": "generate" }`. Builds a new plan for the week starting next Monday (today if it's Monday), keeping locked slots.
  - `{ "action": "set_slot", "slotId": string, "recipeId": string | null, "locked": boolean, "version": number }`. `recipeId` must be in that slot's `o`. Otherwise it returns 422 `not_an_option`.
  - `{ "action": "split", "slotKey": "<day>-<meal>-<memberId>", "on": boolean, "version": number }`. Updates `households.splits`, rebuilds slots for that day, and keeps the others.
  - `{ "action": "refresh_list", "version": number }`. Recomputes the list after price or pick changes.
- Every successful response is `200 { plan: { weekStart, slots, list, stale, version } }`. The function writes `plans` with `version = version + 1`, using `update ... where version = $given`. A mismatch returns `409 { error: "version_conflict", plan: <current> }`.
- Errors: 401 `no_auth`, 404 `no_household`, 422 `unsafe_plan` (if `validatePlan` ever returns anything, nothing is saved; this is a defensive check), 422 `not_an_option`.
- Data is loaded with the caller's JWT (a user-scoped client, so RLS applies). The catalog comes from `rpc('catalog')`. The seed for `generate` is `Date.now() % 1e9`.
- `handlers.ts` holds pure functions taking already-loaded data, `(data, body) => { status, body, write? }`, so `plan_test.ts` can test them without a network.

- [ ] **Step 1: Write the failing tests in `plan_test.ts` against `handlers.ts`**

```ts
Deno.test('generate returns slots, list and version 1 for a new household', ...);
Deno.test('set_slot with a recipe outside the slot options -> 422 not_an_option', ...);
Deno.test('set_slot with an old version -> 409 with current plan', ...);           // review focus 3
Deno.test('split creates a solo slot and leaves other days untouched', ...);
Deno.test('generate refuses to save when validation fails (forced unsafe input) -> 422 unsafe_plan', ...);
```

- [ ] **Step 2: Run them to see them fail**

Run: `deno test supabase/functions/plan/`
Expected: FAIL.

- [ ] **Step 3: Implement `handlers.ts` and `index.ts`**

`index.ts` does auth, loading, calling the handler and writing. Respond to `OPTIONS` with no CORS allow-list (native apps send no Origin), and set `verify_jwt = true`.

- [ ] **Step 4: Run the unit tests**

Expected: pass.

- [ ] **Step 5: Deploy to the branch and run an end-to-end smoke test**

Deploy with `mcp__Supabase__deploy_edge_function` (name `plan`) on the branch ref, including the `_shared/planner` files. Then use `mcp__Supabase__execute_sql` to create a test user and household with the sample family. Get a JWT by signing in with a password over the branch's Auth REST API with `curl` (this session's network allows only `bzgjdldjfyrcyeudonvs.supabase.co`, so the branch host must be added to the environment's allowed hosts first; propose that with `update_environment`). Call `generate`, then `set_slot` with a stale version.
Expected: `200` with 7 days of slots and a list total over £0, then `409 version_conflict`.

- [ ] **Step 6: Commit**

```bash
git add supabase/functions/plan
git commit -m "Backend: plan function (generate, swap, split, refresh) with version checks"
```

---

### Task 7: Stale plans, realtime and account deletion

**Files:**
- Create: `supabase/migrations/20261219000400_plan_stale_realtime.sql`, `supabase/tests/stale_test.sql`, `supabase/functions/delete-account/index.ts`

**Interfaces:**
- Produces:
  - A trigger on `members` (insert, update, delete), `households` (update of `together`, `budget`, `shop`), `hidden_recipes`, `recipes` (household rows) and `ingredient_overrides`. It sets `plans.stale = true` for that household.
  - The `supabase_realtime` publication includes `plans` and `list_state`.
  - `POST /functions/v1/delete-account` (JWT required). It calls `leave_household()` as the user, then deletes the auth user with the service role, and returns `204`. The household and its data go when the last adult leaves (Task 2 trigger).

- [ ] **Step 1: Write `stale_test.sql`**

Insert a household, plan and member. Add an allergy to the member. `assert (select stale from plans where household_id = h)`. Also check that changing `list_state` does not mark the plan stale.

- [ ] **Step 2: Run it on the branch**

Expected: FAIL (no trigger).

- [ ] **Step 3: Write and apply the migration, implement and deploy `delete-account`**

- [ ] **Step 4: Run `stale_test.sql` and `rls_test.sql`**

Expected: both pass.

- [ ] **Step 5: Smoke test deletion**

Create user D with a household, call `delete-account` with D's JWT, then check with `execute_sql` that D's `auth.users` row and household are gone.
Expected: both counts are 0.

- [ ] **Step 6: Commit**

```bash
git add supabase/migrations/20261219000400_plan_stale_realtime.sql supabase/tests/stale_test.sql supabase/functions/delete-account
git commit -m "Backend: stale plans, realtime, account deletion"
```

---

### Task 8: Ship to production

**Files:**
- Modify: `README.md` (a "Backend" section listing the tables, the two new functions and their actions, and how to run the tests)

- [ ] **Step 1: Run every test**

Run: `deno test supabase/functions/`, then `rls_test.sql` and `stale_test.sql` on the branch.
Expected: all pass.

- [ ] **Step 2: Check the concept web build still works against the branch**

Run `select jsonb_typeof(catalog()), jsonb_array_length(catalog()->'items') > 1000;` on the branch.
Expected: `object | true`.

- [ ] **Step 3: Ask Jonny for an explicit "proceed" before merging**

Say what goes to production: 11 new tables, 5 database functions plus their triggers, and 2 Edge Functions. Existing tables and functions are untouched. Rolling back means dropping the new tables, which is reversible while no families use it.

- [ ] **Step 4: Merge the branch**

Use `mcp__Supabase__merge_branch`. Then re-run Step 2's query on production `bzgjdldjfyrcyeudonvs`, and fetch `https://jonnyseager.github.io/family-meal-planner/` to confirm it loads.
Expected: same result as Step 2, and the page returns 200.

- [ ] **Step 5: Delete the branch, update the README, commit and push**

Use `mcp__Supabase__delete_branch` to stop its cost.

```bash
git add README.md && git commit -m "README: backend for the iOS app"
git push -u origin claude/charming-ride-n7dety
```
