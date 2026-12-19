// Real supermarket products. Port of the concept's loadCat, pickAt, prodFor, eff and cheaper.
import type { Ingredient } from './types.ts';

export interface Product {
  key: string; // retailer|rid
  ing: string;
  retailer: string;
  name: string;
  qty: number;
  price: number;
  loyaltyPrice: number | null;
  promo: string | null;
  img: string | null;
  url: string | null;
  pk: number; // pack size in the ingredient's unit
  pu: string;
}
export interface Catalog { updated: string; by: Map<string, Product[]>; all: Map<string, Product> }
export interface RawCatalog { updated: string; rules: Record<string, [string, number]>; items: unknown[][] }
export interface Effective { pack: number; price: number; product: Product | null }

export const RETAILER: Record<string, string> = { Tesco: 'tesco', "Sainsbury's": 'sainsburys', Asda: 'asda', Aldi: 'aldi', Morrisons: 'morrisons' };
const RETAILERS = Object.values(RETAILER);

export function parseCatalog(c: RawCatalog): Catalog {
  const by = new Map<string, Product[]>(), all = new Map<string, Product>();
  for (const row of c.items || []) {
    const [ing, r, rid, name, qty, price, lp, promo, img, url] = row as [string, string, string, string, number, number, number | null, string | null, string | null, string | null];
    const rule = c.rules?.[ing];
    if (!rule || !(+qty > 0) || !(+price > 0)) continue;
    const p: Product = {
      key: `${r}|${rid}`, ing, retailer: r, name, qty: +qty, price: +price,
      loyaltyPrice: lp != null && +lp > 0 && +lp < +price ? +lp : null,
      promo: promo ?? null, img: img || null, url: url ?? null, pk: +qty * +rule[1], pu: rule[0],
    };
    if (!by.has(ing)) by.set(ing, []);
    by.get(ing)!.push(p);
    all.set(`${ing}@${p.key}`, p);
  }
  return { updated: c.updated, by, all };
}

const perUnit = (p: Product) => p.price / p.pk;

export function pickAt(g: Ingredient, retailer: string, cat: Catalog): Product | null {
  const ps = (cat.by.get(g.id) || []).filter((p) => p.retailer === retailer);
  if (!ps.length) return null;
  const fit = ps.filter((p) => p.pk >= g.pack * 0.4 && p.pk <= g.pack * 2.5);
  return (fit.length ? fit : ps).reduce((a, b) => (perUnit(b) < perUnit(a) ? b : a));
}

export function effective(g: Ingredient, cat: Catalog | null, shop: string | null, picks: Record<string, string>,
  override?: { pack?: number | null; price?: number | null }): Effective {
  if (cat) {
    const k = picks[g.id];
    const picked = k ? cat.all.get(`${g.id}@${k}`) : undefined;
    if (picked) return { pack: picked.pk, price: picked.price, product: picked };
    const r = shop ? RETAILER[shop] : undefined;
    const p = r ? pickAt(g, r, cat) : null;
    if (p) return { pack: p.pk, price: p.price, product: p };
  }
  return { pack: override?.pack ?? g.pack, price: override?.price ?? g.price, product: null };
}

export function cheaperElsewhere(g: Ingredient, q: number, cost: number, cat: Catalog | null, shop: string | null):
  { retailer: string; cost: number; save: number } | null {
  if (!cat) return null;
  const mine = shop ? RETAILER[shop] : undefined;
  let best: { retailer: string; cost: number; save: number } | null = null;
  for (const r of RETAILERS) {
    if (r === mine) continue;
    const a = pickAt(g, r, cat);
    if (!a) continue;
    const c = Math.max(1, Math.ceil(q / a.pk - 1e-6)) * a.price;
    if (c < cost - 0.1 && (!best || c < best.cost)) best = { retailer: r, cost: c, save: cost - c };
  }
  return best;
}
