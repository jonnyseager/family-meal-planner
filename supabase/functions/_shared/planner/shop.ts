// The shopping list. Port of the concept's shop().
import { type Catalog, cheaperElsewhere, type Effective, type Product } from './catalog.ts';
import type { Ingredient, Recipe, Slot } from './types.ts';

export interface ListLine {
  ingredientId: string;
  name: string;
  aisle: number;
  unit: string;
  qty: number;
  packs: number;
  cost: number;
  leftover: number;
  staple: boolean;
  product: Product | null;
  cheaper: { retailer: string; cost: number; save: number } | null;
}
export interface ShoppingList { lines: ListLine[]; total: number; waste: number; kept: number; saving: number }

export function buildList(slots: Slot[], recipes: Map<string, Recipe>, ings: Map<string, Ingredient>,
  eff: Map<string, Effective>, cat: Catalog | null, shop: string | null): ShoppingList {
  const need = new Map<string, number>();
  for (const s of slots) {
    const r = s.r ? recipes.get(s.r) : undefined;
    if (!r) continue;
    for (const [i, q] of r.items) need.set(i, (need.get(i) || 0) + q * s.p);
  }
  const lines: ListLine[] = [];
  let total = 0, waste = 0, kept = 0, saving = 0;
  for (const [id, q] of need) {
    const g = ings.get(id);
    if (!g) continue;
    const e = eff.get(id) ?? { pack: g.pack, price: g.price, product: null };
    const base = { ingredientId: id, name: g.name, aisle: g.aisle, unit: g.unit, qty: q, product: e.product };
    if (g.staple) {
      lines.push({ ...base, packs: 0, cost: 0, leftover: 0, staple: true, cheaper: null });
      continue;
    }
    const packs = Math.max(1, Math.ceil(q / e.pack - 1e-6));
    const cost = packs * e.price, left = packs * e.pack - q, lv = (left / e.pack) * e.price;
    if (g.fresh) waste += lv; else kept += lv;
    total += cost;
    const cheaper = cheaperElsewhere(g, q, cost, cat, shop);
    if (cheaper) saving += cheaper.save;
    lines.push({ ...base, packs, cost, leftover: left, staple: false, cheaper });
  }
  lines.sort((a, b) => a.aisle - b.aisle || a.name.localeCompare(b.name));
  return { lines, total, waste, kept, saving };
}
