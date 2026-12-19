import { assert, assertEquals, assertFalse } from 'jsr:@std/assert@1';
import { compatible, options, recipeTags } from './tags.ts';
import { sampleFamily, seed } from './fixtures.ts';
import type { Member } from './types.ts';

const { ingredients, recipes } = seed();
const I = new Map(ingredients.map((g) => [g.id, g]));
const R = (id: string) => recipes.find((r) => r.id === id)!;
const fam = sampleFamily();
const sam = fam.members.find((m) => m.name === 'Sam')!;
const alex = fam.members.find((m) => m.name === 'Alex')!;
const withAllergy = (m: Member, a: string): Member => ({ ...m, allergies: [...m.allergies, a] });
const veg: Member = { ...sam, diet: 'veg' };

Deno.test('recipe tags combine ingredient tags and xtags', () => {
  const t = recipeTags({ ...R('d6'), xtags: ['nuts'] }, I)!;
  assert(t.has('nuts'));
  assertFalse(t.has('meat'));
  assert(recipeTags(R('d1'), I)!.has('meat'));
});
Deno.test('nut allergy excludes peanut butter toast', () => assertFalse(compatible(R('b6'), withAllergy(sam, 'nuts'), I)));
Deno.test('veg excludes meat and fish', () => {
  assertFalse(compatible(R('d1'), veg, I));
  assertFalse(compatible(R('d14'), veg, I));
  assert(compatible(R('d6'), veg, I));
});
Deno.test('dislike word matches recipe or ingredient name', () => {
  assertFalse(compatible(R('d11'), alex, I)); // mushrooms
  assert(compatible(R('d6'), alex, I));
});
Deno.test('xtags count as allergens', () => assertFalse(compatible({ ...R('d6'), xtags: ['nuts'] }, withAllergy(sam, 'nuts'), I)));
Deno.test('recipe with unknown ingredient is never compatible', () => {
  const bad = { ...R('d6'), items: [['zzz', 1]] as [string, number][] };
  assertEquals(recipeTags(bad, I), null);
  assertFalse(compatible(bad, sam, I));
});
Deno.test('options respects hidden', () => {
  assert(options('dinner', [sam], recipes, I, []).includes('d1'));
  assertFalse(options('dinner', [sam], recipes, I, ['d1']).includes('d1'));
});
Deno.test('options for a group must suit everyone', () => {
  const o = options('dinner', [sam, withAllergy(alex, 'fish')], recipes, I, []);
  assertFalse(o.includes('d4'));
  assertFalse(o.includes('d11'));
  assert(o.includes('d1'));
});
