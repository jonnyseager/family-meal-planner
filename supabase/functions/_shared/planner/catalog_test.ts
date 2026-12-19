import { assert, assertEquals } from 'jsr:@std/assert@1';
import { cheaperElsewhere, effective, parseCatalog, pickAt } from './catalog.ts';
import { seed } from './fixtures.ts';

const { ingredients } = seed();
const rice = ingredients.find((g) => g.id === 'ric')!; // estimate: 1000g for £1.00
//            ing    retailer   rid  name               qty   price lp    promo img   url
const cat = parseCatalog({
  updated: '2026-12-01',
  rules: { ric: ['g', 1], pas: ['g', 1] },
  items: [
    ['ric', 'tesco', 't1', 'Tesco rice 1kg', 1000, 1.20, null, null, 'img/t1.jpg', null],
    ['ric', 'tesco', 't5', 'Tesco rice 5kg', 5000, 4.00, null, null, null, null],
    ['ric', 'aldi', 'a1', 'Aldi rice 1kg', 1000, 0.79, null, null, null, null],
    ['ric', 'asda', 's1', 'Asda rice 1kg', 1000, 1.15, 1.30, null, null, null],
    ['ric', 'morrisons', 'm0', 'Broken row', 0, 1.0, null, null, null, null],
    ['zzz', 'tesco', 'x', 'No rule', 100, 1, null, null, null, null],
  ],
});

Deno.test('parseCatalog skips rows with no rule or bad qty/price, keeps loyalty only when lower', () => {
  assertEquals(cat.by.get('ric')!.length, 4);
  assertEquals(cat.by.has('zzz'), false);
  assertEquals(cat.by.get('ric')!.find((p) => p.retailer === 'asda')!.loyaltyPrice, null);
});
Deno.test('pickAt prefers sensible pack sizes over a cheaper giant pack', () => {
  assertEquals(pickAt(rice, 'tesco', cat)!.key, 'tesco|t1');
});
Deno.test('pickAt falls back to cheapest per unit when no pack fits', () => {
  assertEquals(pickAt({ ...rice, pack: 100 }, 'tesco', cat)!.key, 'tesco|t5');
  assertEquals(pickAt(rice, 'sainsburys', cat), null);
});
Deno.test('effective: user pick beats shop default beats override beats estimate', () => {
  assertEquals(effective(rice, cat, 'Tesco', { ric: 'aldi|a1' }).product!.key, 'aldi|a1');
  assertEquals(effective(rice, cat, 'Tesco', {}).product!.key, 'tesco|t1');
  assertEquals(effective(rice, cat, "Sainsbury's", {}, { price: 2 }).price, 2);
  const e = effective(rice, cat, "Sainsbury's", {});
  assertEquals([e.pack, e.price, e.product], [1000, 1, null]);
});
Deno.test('a pick that no longer exists falls back to the shop default', () => {
  assertEquals(effective(rice, cat, 'Tesco', { ric: 'tesco|gone' }).product!.key, 'tesco|t1');
});
Deno.test('no catalog -> estimate pack and price', () => {
  const e = effective(rice, null, 'Tesco', {});
  assertEquals([e.pack, e.price, e.product], [1000, 1, null]);
});
Deno.test('cheaperElsewhere finds the cheapest other shop and ignores 10p or less', () => {
  const c = cheaperElsewhere(rice, 600, 1.20, cat, 'Tesco')!;
  assertEquals(c.retailer, 'aldi');
  assert(Math.abs(c.save - 0.41) < 1e-9);
  assertEquals(cheaperElsewhere(rice, 600, 0.85, cat, 'Tesco'), null); // Aldi saves only 6p
});
