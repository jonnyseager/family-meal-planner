// Plan optimiser and allergy validation. Port of the concept's rng, score and generate.
import type { Effective } from './catalog.ts';
import { buildSlots } from './slots.ts';
import { options, recipeTags } from './tags.ts';
import type { Household, Ingredient, Meal, Member, Recipe, Slot } from './types.ts';

export interface PlanInput {
  members: Member[];
  recipes: Recipe[];
  ings: Map<string, Ingredient>;
  eff: Map<string, Effective>;
  hh: Household;
  previous: Slot[] | null;
  seed: number;
}
export interface Violation { slotId: string; memberId: string; reason: 'allergen' | 'diet' | 'unknown_recipe' | 'unsafe_recipe' }

const W: Record<Meal, number> = { breakfast: 0.6, lunch: 1.5, dinner: 4, snack: 0.25 };

export function rng(a: number): () => number {
  return () => {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// Cost and waste only (no "cheaper elsewhere"): the optimiser calls this thousands of times.
function totals(sl: Slot[], RM: Map<string, Recipe>, ings: Map<string, Ingredient>, eff: Map<string, Effective>) {
  const need = new Map<string, number>();
  for (const s of sl) {
    const r = s.r ? RM.get(s.r) : undefined;
    if (!r) continue;
    for (const [i, q] of r.items) need.set(i, (need.get(i) || 0) + q * s.p);
  }
  let total = 0, waste = 0;
  for (const [id, q] of need) {
    const g = ings.get(id);
    if (!g || g.staple) continue;
    const e = eff.get(id) ?? { pack: g.pack, price: g.price };
    const packs = Math.max(1, Math.ceil(q / e.pack - 1e-6));
    total += packs * e.price;
    if (g.fresh) waste += ((packs * e.pack - q) / e.pack) * e.price;
  }
  return { total, waste };
}

function score(sl: Slot[], taste: Record<string, number>, hh: Household, RM: Map<string, Recipe>, ings: Map<string, Ingredient>, eff: Map<string, Effective>) {
  const rep: Record<string, number> = {}, rw: Record<string, number> = {};
  let pen = 0, tst = 0;
  for (const s of sl) {
    if (!s.r || s.fixed) continue;
    const solo = s.meal === 'snack' || (s.who.length === 1 && !hh.together[s.meal as 'breakfast']);
    const k = solo ? `${s.r}|${s.who[0]}` : s.r;
    rep[k] = (rep[k] || 0) + 1; rw[k] = W[s.meal];
    if (s.meal === 'snack') { const dk = `d${s.d}${k}`; rep[dk] = (rep[dk] || 0) + 1; rw[dk] = 1.5; }
    tst += (taste[s.r] || 0) * (s.meal === 'dinner' ? 1 : 0.4);
  }
  for (const k in rep) { const c = rep[k]; pen += (rw[k] * c * (c - 1)) / 2; }
  const { total, waste } = totals(sl, RM, ings, eff);
  return Math.max(0, total - hh.budget) * 25 + total * 0.2 + waste * 0.6 + pen + tst;
}

export function generatePlanDetailed(input: PlanInput): { slots: Slot[]; startScore: number; finalScore: number } {
  const { members, recipes, ings, eff, hh, previous, seed } = input;
  const RM = new Map(recipes.map((r) => [r.id, r]));
  const MM = new Map(members.map((m) => [m.id, m]));
  const old: Record<string, string> = {};
  for (const s of previous || []) if (s.locked && !s.fixed && s.r) old[s.id] = s.r;
  const rnd = rng(seed), sl = buildSlots(members, RM, ings, hh), taste: Record<string, number> = {};
  for (const id of RM.keys()) taste[id] = rnd() * 1.2;
  for (const s of sl) {
    if (s.fixed) { s.o = s.r ? [s.r] : []; continue; }
    s.o = options(s.meal, s.who.map((id) => MM.get(id)!), recipes, ings, hh.hidden);
    const keep = old[s.id];
    if (keep && s.o.includes(keep)) { s.r = keep; s.locked = true; }
    else s.r = s.o.length ? s.o[Math.floor(rnd() * s.o.length)] : null;
  }
  const free = sl.filter((s) => !s.fixed && !s.locked && s.o.length > 1);
  const startScore = score(sl, taste, hh, RM, ings, eff);
  let finalScore = startScore;
  if (free.length) {
    let j = startScore, best = j, snap = sl.map((s) => s.r);
    const N = Math.min(7000, 180 * free.length);
    for (let it = 0; it < N; it++) {
      const s = free[Math.floor(rnd() * free.length)], o = s.r, n = s.o[Math.floor(rnd() * s.o.length)];
      if (n === o) continue;
      s.r = n;
      const nj = score(sl, taste, hh, RM, ings, eff), T = 2.5 * (1 - it / N) + 0.03;
      if (nj <= j || rnd() < Math.exp((j - nj) / T)) { j = nj; if (j < best) { best = j; snap = sl.map((s) => s.r); } }
      else s.r = o;
    }
    sl.forEach((s, i) => (s.r = snap[i]));
    finalScore = best;
  }
  return { slots: sl, startScore, finalScore };
}

export const generatePlan = (input: PlanInput): Slot[] => generatePlanDetailed(input).slots;

/** Every way a plan could hurt someone. Dislikes are not violations. */
export function validatePlan(slots: Slot[], members: Map<string, Member>, recipes: Map<string, Recipe>, ings: Map<string, Ingredient>): Violation[] {
  const out: Violation[] = [];
  for (const s of slots) {
    if (!s.r) continue;
    const r = recipes.get(s.r);
    for (const mid of s.who) {
      if (!r) { out.push({ slotId: s.id, memberId: mid, reason: 'unknown_recipe' }); continue; }
      const t = recipeTags(r, ings);
      if (!t) { out.push({ slotId: s.id, memberId: mid, reason: 'unsafe_recipe' }); continue; }
      const m = members.get(mid);
      if (!m) continue;
      if (m.diet === 'veg' && (t.has('meat') || t.has('fish'))) out.push({ slotId: s.id, memberId: mid, reason: 'diet' });
      if (m.allergies.some((a) => t.has(a))) out.push({ slotId: s.id, memberId: mid, reason: 'allergen' });
    }
  }
  return out;
}
