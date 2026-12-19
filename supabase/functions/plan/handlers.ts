// Pure request handling for the plan function. No network or database access here: index.ts loads and writes.
import { type Catalog, effective, type Effective } from '../_shared/planner/catalog.ts';
import { generatePlan, validatePlan } from '../_shared/planner/generate.ts';
import { buildList, type ShoppingList } from '../_shared/planner/shop.ts';
import { options } from '../_shared/planner/tags.ts';
import type { Household, Ingredient, Member, Recipe, Slot } from '../_shared/planner/types.ts';

export interface StoredPlan { weekStart: string; slots: Slot[]; list: ShoppingList; stale: boolean; version: number }
export interface PlanData {
  members: Member[];
  hh: Household;
  recipes: Recipe[];
  ingredients: Ingredient[];
  overrides: Record<string, { pack?: number | null; price?: number | null }>;
  picks: Record<string, string>;
  catalog: Catalog | null;
  plan: StoredPlan | null;
  today: Date;
  seed: number;
}
export type Body =
  | { action: 'generate' }
  | { action: 'set_slot'; slotId: string; recipeId: string | null; locked: boolean; version: number }
  | { action: 'split'; slotKey: string; on: boolean; version: number }
  | { action: 'refresh_list'; version: number };
export interface Write { plan: StoredPlan; expectedVersion: number | null; splits?: Record<string, boolean> }
// deno-lint-ignore no-explicit-any
export interface Result { status: number; body: any; write?: Write }

/** Next Monday, or today if it is Monday, by the UK calendar (the app's users are in the UK). */
export function weekStartFor(today: Date): string {
  const [y, mo, da] = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/London', year: 'numeric', month: '2-digit', day: '2-digit' })
    .format(today).split('-').map(Number);
  const t = new Date(Date.UTC(y, mo - 1, da));
  const dw = t.getUTCDay();
  t.setUTCDate(t.getUTCDate() + (dw === 1 ? 0 : (8 - dw) % 7));
  return t.toISOString().slice(0, 10);
}

const err = (status: number, error: string, plan?: StoredPlan | null): Result => ({ status, body: plan ? { error, plan } : { error } });

function context(d: PlanData, hh: Household = d.hh) {
  const ings = new Map(d.ingredients.map((g) => [g.id, g]));
  const RM = new Map(d.recipes.map((r) => [r.id, r]));
  const MM = new Map(d.members.map((m) => [m.id, m]));
  const eff = new Map<string, Effective>(d.ingredients.map((g) => [g.id, effective(g, d.catalog, hh.shop, d.picks, d.overrides[g.id])]));
  const list = (slots: Slot[]) => buildList(slots, RM, ings, eff, d.catalog, hh.shop);
  return { ings, RM, MM, eff, list };
}

function save(d: PlanData, slots: Slot[], list: ShoppingList, opts: { stale?: boolean; weekStart?: string; splits?: Record<string, boolean> } = {}): Result {
  const plan: StoredPlan = {
    weekStart: opts.weekStart ?? d.plan?.weekStart ?? weekStartFor(d.today),
    slots, list, stale: opts.stale ?? d.plan?.stale ?? false, version: (d.plan?.version ?? 0) + 1,
  };
  return { status: 200, body: { plan }, write: { plan, expectedVersion: d.plan?.version ?? null, ...(opts.splits ? { splits: opts.splits } : {}) } };
}

/** `tamper` exists only so tests can prove an unsafe plan is never saved. */
export function handle(d: PlanData, body: Body, tamper?: (s: Slot[]) => Slot[]): Result {
  const c = context(d);
  const violations = (slots: Slot[]) => validatePlan(slots, c.MM, c.RM, c.ings);
  const safe = (slots: Slot[]) => violations(slots).length === 0;

  if (body.action === 'generate') {
    let slots = generatePlan({ members: d.members, recipes: d.recipes, ings: c.ings, eff: c.eff, hh: d.hh, previous: d.plan?.slots ?? null, seed: d.seed });
    if (tamper) slots = tamper(slots);
    if (!safe(slots)) return err(422, 'unsafe_plan');
    return save(d, slots, c.list(slots), { stale: false, weekStart: weekStartFor(d.today) });
  }

  if (!d.plan) return err(404, 'no_plan');
  if (body.version !== d.plan.version) return err(409, 'version_conflict', d.plan);

  if (body.action === 'set_slot') {
    const s = d.plan.slots.find((x) => x.id === body.slotId);
    if (!s) return err(404, 'slot_not_found');
    if (s.fixed) return err(422, 'fixed_slot');
    if (body.recipeId !== null) {
      const now = options(s.meal, s.who.map((id) => c.MM.get(id)!).filter(Boolean), d.recipes, c.ings, []);
      if (!s.o.includes(body.recipeId) || !now.includes(body.recipeId)) return err(422, 'not_an_option');
    }
    const slots = d.plan.slots.map((x) => (x.id === s.id ? { ...x, r: body.recipeId, locked: body.recipeId !== null && body.locked } : x));
    // A plan can already hold unsafe slots after someone's allergies change (it is then marked stale).
    // Allow any swap that fixes or leaves those alone, but never one that adds a violation.
    const before = violations(d.plan.slots), after = violations(slots);
    if (after.some((v) => v.slotId === s.id) || after.length > before.length) {
      return { status: 422, body: { error: 'unsafe_plan', violations: after } };
    }
    return save(d, slots, c.list(slots));
  }

  if (body.action === 'split') {
    const m = body.slotKey.match(/^([0-6])-(breakfast|lunch|dinner)-(.+)$/);
    if (!m || !c.MM.has(m[3])) return err(422, 'bad_slot_key');
    const day = +m[1];
    const splits = { ...d.hh.splits };
    if (body.on) splits[body.slotKey] = true; else delete splits[body.slotKey];
    const hh = { ...d.hh, splits };
    // Keep every other day exactly as it is by locking it for this run, then restore the real lock flags.
    const realLock = new Map(d.plan.slots.map((x) => [x.id, x.locked]));
    const previous = d.plan.slots.map((x) => (x.d !== day && x.r ? { ...x, locked: true } : x));
    const fresh = generatePlan({ members: d.members, recipes: d.recipes, ings: c.ings, eff: c.eff, hh, previous, seed: d.seed });
    const slots = fresh.map((x) => (realLock.has(x.id) && x.d !== day ? { ...x, locked: realLock.get(x.id)! } : x));
    if (!safe(slots)) return err(422, 'unsafe_plan');
    const c2 = context(d, hh);
    return save(d, slots, c2.list(slots), { splits });
  }

  if (body.action === 'refresh_list') return save(d, d.plan.slots, c.list(d.plan.slots));
  return err(400, 'bad_action');
}
