import { assert, assertEquals } from 'jsr:@std/assert@1';
import { buildSlots } from './slots.ts';
import { sampleFamily, seed } from './fixtures.ts';
import type { Household, Member } from './types.ts';

const { ingredients, recipes } = seed();
const I = new Map(ingredients.map((g) => [g.id, g]));
const RM = new Map(recipes.map((r) => [r.id, r]));
const build = (members: Member[], hh: Household) => buildSlots(members, RM, I, hh);
const fam = sampleFamily();
const id = (n: string) => fam.members.find((m) => m.name === n)!.id;

Deno.test('sample family: Leo has a fixed, locked porridge every day', () => {
  const s = build(fam.members, fam.hh);
  const leo = s.filter((x) => x.meal === 'breakfast' && x.who[0] === id('Leo'));
  assertEquals(leo.length, 7);
  assert(leo.every((x) => x.fixed && x.locked && x.r === 'b1'));
});
Deno.test('dinner is one shared slot per day when everyone is compatible', () => {
  const d = build(fam.members, fam.hh).filter((x) => x.meal === 'dinner');
  assertEquals(d.length, 7);
  assert(d.every((x) => x.who.length === 4));
});
Deno.test('a split gives that person their own dinner slot', () => {
  const hh = { ...fam.hh, splits: { [`2-dinner-${id('Mia')}`]: true } };
  const d2 = build(fam.members, hh).filter((x) => x.meal === 'dinner' && x.d === 2);
  assertEquals(d2.length, 2);
  assert(d2.some((x) => x.who.length === 1 && x.who[0] === id('Mia')));
  assertEquals(build(fam.members, hh).filter((x) => x.meal === 'dinner' && x.d === 3).length, 1);
});
Deno.test('snack count follows schedule', () => {
  const sn = build(fam.members, fam.hh).filter((x) => x.meal === 'snack');
  assertEquals(sn.length, 42);
  assertEquals(sn.filter((x) => x.d === 0).length, 6);
});
Deno.test('portion weight p is the sum of age multipliers', () => {
  const d = build(fam.members, fam.hh).find((x) => x.meal === 'dinner')!;
  assertEquals(Math.round(d.p * 100) / 100, 3.25);
});
Deno.test('kids get no weekday lunch slot', () => {
  const l = build(fam.members, fam.hh).filter((x) => x.meal === 'lunch');
  assert(!l.some((x) => x.d < 5 && (x.who.includes(id('Mia')) || x.who.includes(id('Leo')))));
  assert(l.some((x) => x.d === 5 && x.who.includes(id('Mia'))));
});
Deno.test('a fixed item that is unsafe for the person is ignored, not kept', () => {
  const members = fam.members.map((m) => m.name === 'Leo' ? { ...m, allergies: ['gluten'] } : m); // porridge oats contain gluten
  const leo = build(members, fam.hh).filter((x) => x.meal === 'breakfast' && x.who[0] === id('Leo'));
  assert(leo.every((x) => !x.fixed && x.r === null));
});
Deno.test('new slots start with empty options and no recipe', () => {
  const s = build(fam.members, fam.hh).filter((x) => !x.fixed);
  assert(s.every((x) => x.r === null && x.o.length === 0 && !x.locked));
});

Deno.test('a fixed item is kept even when its name matches a dislike (the person chose it)', () => {
  const { ingredients, recipes } = seed();
  const ings = new Map(ingredients.map((g) => [g.id, g]));
  const RM = new Map(recipes.map((r) => [r.id, r]));
  const { members, hh } = sampleFamily();
  const b1 = RM.get('b1')!;
  const leo = members.find((m) => m.name === 'Leo')!;
  leo.dislikes = b1.name.split(' ')[0].toLowerCase();
  const sl = buildSlots(members, RM, ings, hh);
  assert(sl.some((s) => s.fixed && s.who[0] === leo.id && s.r === 'b1'));
});
