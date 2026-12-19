import { assert, assertEquals } from 'jsr:@std/assert@1';
import { buildList } from './shop.ts';
import { seed } from './fixtures.ts';
import type { Recipe, Slot } from './types.ts';

const { ingredients, recipes } = seed();
const I = new Map(ingredients.map((g) => [g.id, g]));
const est = new Map(ingredients.map((g) => [g.id, { pack: g.pack, price: g.price, product: null }]));
const slot = (r: string | null, p: number, id = 's' + Math.random()): Slot =>
  ({ id, d: 0, meal: 'dinner', who: ['x'], p, r, locked: false, fixed: false, o: [] });
const R = (rs: Recipe[]) => new Map(rs.map((r) => [r.id, r]));
const only = (items: [string, number][]): Recipe => ({ id: 'q', name: 'Q', meal: 'dinner', mins: 0, items, method: '', xtags: [] });
const line = (l: ReturnType<typeof buildList>, id: string) => l.lines.find((x) => x.ingredientId === id)!;

Deno.test('600g of rice from 1kg packs is 1 pack with 400g left', () => {
  const l = buildList([slot('q', 1)], R([only([['ric', 600]])]), I, est, null, null);
  const r = line(l, 'ric');
  assertEquals([r.packs, r.cost, r.leftover], [1, 1, 400]);
  assertEquals(l.total, 1);
});
Deno.test('1.2kg of rice is 2 packs', () => {
  const l = buildList([slot('q', 2)], R([only([['ric', 600]])]), I, est, null, null);
  assertEquals(line(l, 'ric').packs, 2);
});
Deno.test('exactly one pack is one pack (no float creep)', () => {
  const l = buildList([slot('q', 3), slot('q', 7)], R([only([['ric', 100]])]), I, est, null, null);
  assertEquals(line(l, 'ric').packs, 1);
});
Deno.test('staples cost nothing and are listed', () => {
  const l = buildList([slot('q', 1)], R([only([['oil', 5], ['stk', 1]])]), I, est, null, null);
  assertEquals(l.total, 0);
  assert(line(l, 'oil').staple && line(l, 'oil').cost === 0 && line(l, 'oil').packs === 0);
  assert(line(l, 'stk').staple);
});
Deno.test('fresh leftovers count as waste, cupboard leftovers as kept', () => {
  const l = buildList([slot('q', 1)], R([only([['car', 500], ['ric', 500]])]), I, est, null, null);
  assert(Math.abs(l.waste - 0.275) < 1e-9); // half a £0.55 bag of carrots
  assert(Math.abs(l.kept - 0.5) < 1e-9); // half a £1 bag of rice
});
Deno.test('empty slots (r null) add nothing', () => {
  const l = buildList([slot(null, 4)], R(recipes), I, est, null, null);
  assertEquals([l.lines.length, l.total], [0, 0]);
});
Deno.test('lines are grouped by aisle then name', () => {
  const l = buildList([slot('d1', 1)], R(recipes), I, est, null, null);
  const keys = l.lines.map((x) => [x.aisle, x.name] as const);
  const sorted = [...keys].sort((a, b) => a[0] - b[0] || a[1].localeCompare(b[1]));
  assertEquals(keys, sorted);
});
