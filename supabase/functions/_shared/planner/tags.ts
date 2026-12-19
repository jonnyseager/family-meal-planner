import type { AgeBand, Ingredient, Meal, Member, Recipe } from './types.ts';

export const AGE_MULT: Record<AgeBand, number> = { t: 0.4, y: 0.55, c: 0.7, o: 0.9, a: 1 };

/** All allergen and diet tags a recipe carries. Null when an item's ingredient is unknown: such a recipe is unsafe. */
export function recipeTags(r: Recipe, ings: Map<string, Ingredient>): Set<string> | null {
  const t = new Set(r.xtags || []);
  for (const [id] of r.items) {
    const g = ings.get(id);
    if (!g) return null;
    for (const x of g.tags) t.add(x);
  }
  return t;
}

/** Safety only: known ingredients, diet and allergies. Dislikes are a preference, not a safety rule. */
export function safeFor(r: Recipe, m: Member, ings: Map<string, Ingredient>): boolean {
  const t = recipeTags(r, ings);
  if (!t) return false;
  if (m.diet === 'veg' && (t.has('meat') || t.has('fish'))) return false;
  return !m.allergies.some((a) => t.has(a));
}

export function compatible(r: Recipe, m: Member, ings: Map<string, Ingredient>): boolean {
  if (!safeFor(r, m, ings)) return false;
  const words = m.dislikes.split(',').map((w) => w.trim().toLowerCase()).filter(Boolean);
  if (words.length) {
    const hay = (r.name + ' ' + r.items.map(([i]) => ings.get(i)?.name || '').join(' ')).toLowerCase();
    if (words.some((w) => hay.includes(w))) return false;
  }
  return true;
}

export function options(meal: Meal, who: Member[], recipes: Iterable<Recipe>, ings: Map<string, Ingredient>, hidden: string[]): string[] {
  const out: string[] = [];
  for (const r of recipes) {
    if (r.meal !== meal || hidden.includes(r.id)) continue;
    if (who.every((m) => compatible(r, m, ings))) out.push(r.id);
  }
  return out;
}
