import { AGE_MULT, options, safeFor } from './tags.ts';
import { type Household, type Ingredient, MEALS, type Member, type Recipe, type Slot } from './types.ts';

/** Port of the concept's buildSlots. A fixed item is honoured only when it is safe for that person (dislikes don't count: they chose it). */
export function buildSlots(members: Member[], recipes: Map<string, Recipe>, ings: Map<string, Ingredient>, hh: Household): Slot[] {
  const sl: Slot[] = [];
  const all = [...recipes.values()];
  const safeFixed = (m: Member, key: keyof Member['fixed']) => {
    const r = m.fixed[key] ? recipes.get(m.fixed[key]) : undefined;
    return r && safeFor(r, m, ings) ? r.id : null;
  };
  const slot = (id: string, d: number, meal: Slot['meal'], who: string[], r: string | null = null, fixed = false): Slot =>
    ({ id, d, meal, who, p: 0, r, locked: fixed, fixed, o: [] });

  for (let d = 0; d < 7; d++) {
    for (const meal of MEALS) {
      const eat = members.filter((m) => m.sched[meal][d]);
      const fx = eat.filter((m) => safeFixed(m, meal));
      for (const m of fx) sl.push(slot(`${d}-${meal}-f-${m.id}`, d, meal, [m.id], safeFixed(m, meal), true));
      const rest = eat.filter((m) => !fx.includes(m));
      const solo = rest.filter((m) => !hh.together[meal] || hh.splits[`${d}-${meal}-${m.id}`]);
      for (const m of solo) sl.push(slot(`${d}-${meal}-${m.id}`, d, meal, [m.id]));
      const groups: Member[][] = [];
      for (const m of rest.filter((m) => !solo.includes(m))) {
        const g = groups.find((g) => options(meal, [...g, m], all, ings, hh.hidden).length);
        if (g) g.push(m); else groups.push([m]);
      }
      for (const g of groups) sl.push(slot(`${d}-${meal}-${g.map((m) => m.id).join('.')}`, d, meal, g.map((m) => m.id)));
    }
    for (const m of members) {
      const f = safeFixed(m, 'snack');
      for (let i = 0; i < (+m.sched.snacks[d] || 0); i++) sl.push(slot(`${d}-snack-${m.id}-${i}`, d, 'snack', [m.id], f, !!f));
    }
  }
  const byId = new Map(members.map((m) => [m.id, m]));
  for (const s of sl) s.p = s.who.reduce((a, id) => a + AGE_MULT[byId.get(id)?.age ?? 'a'], 0);
  return sl;
}
