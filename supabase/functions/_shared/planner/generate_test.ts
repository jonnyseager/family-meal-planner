import { assert, assertEquals } from 'jsr:@std/assert@1';
import { generatePlan, generatePlanDetailed, rng, validatePlan } from './generate.ts';
import { sampleFamily, seed } from './fixtures.ts';
import { ALLERGENS, type Household, type Member } from './types.ts';

const { ingredients, recipes } = seed();
const ings = new Map(ingredients.map((g) => [g.id, g]));
const eff = new Map(ingredients.map((g) => [g.id, { pack: g.pack, price: g.price, product: null }]));
const RM = new Map(recipes.map((r) => [r.id, r]));
const fam = sampleFamily();
const input = (members: Member[] = fam.members, hh: Household = fam.hh, seedN = 1, previous: ReturnType<typeof generatePlan> | null = null) =>
  ({ members, recipes, ings, eff, hh, previous, seed: seedN });
const MM = (ms: Member[]) => new Map(ms.map((m) => [m.id, m]));

Deno.test('rng matches the concept (mulberry32)', () => {
  const r = rng(42);
  assertEquals([r(), r()].map((x) => Math.round(x * 1e6)), [601104, 448291]);
});
Deno.test('same seed, same plan', () => {
  assertEquals(generatePlan(input(undefined, undefined, 7)).map((s) => s.r), generatePlan(input(undefined, undefined, 7)).map((s) => s.r));
});
Deno.test('every slot filled for the sample family, and each slot carries its options', () => {
  const s = generatePlan(input());
  assert(s.every((x) => x.r !== null));
  assert(s.filter((x) => !x.fixed).every((x) => x.o.includes(x.r!)));
});
Deno.test('allergy fuzz: 200 seeds, random allergy sets, validatePlan is always empty', () => {
  for (let n = 1; n <= 200; n++) {
    const r = rng(n * 7919);
    const members = fam.members.map((m) => ({
      ...m,
      allergies: ALLERGENS.filter(() => r() < 0.25),
      diet: (r() < 0.2 ? 'veg' : 'all') as Member['diet'],
    }));
    const s = generatePlan(input(members, fam.hh, n));
    assertEquals(validatePlan(s, MM(members), RM, ings), [], `seed ${n}`);
  }
});
Deno.test('no compatible recipe leaves the slot empty, never unsafe', () => {
  const members = fam.members.map((m) => m.name === 'Sam' ? { ...m, allergies: ['gluten', 'dairy', 'egg'] } : m);
  const s = generatePlan(input(members));
  const samBreakfast = s.filter((x) => x.meal === 'breakfast' && x.who.includes('m-sam'));
  assertEquals(samBreakfast.length, 7);
  assert(samBreakfast.every((x) => x.r === null && x.o.length === 0));
  assertEquals(validatePlan(s, MM(members), RM, ings), []);
});
Deno.test('locked slots survive a re-plan', () => {
  const first = generatePlan(input());
  const target = first.find((x) => x.meal === 'dinner' && x.d === 3)!;
  const other = target.o.find((o) => o !== target.r)!;
  const prev = first.map((x) => (x.id === target.id ? { ...x, r: other, locked: true } : x));
  const again = generatePlan(input(undefined, undefined, 99, prev));
  const t = again.find((x) => x.id === target.id)!;
  assertEquals([t.r, t.locked], [other, true]);
});
Deno.test('a locked recipe that became unsafe is dropped, not kept', () => {
  const first = generatePlan(input());
  const target = first.find((x) => x.meal === 'dinner' && x.d === 1)!;
  const prev = first.map((x) => (x.id === target.id ? { ...x, r: 'd1', locked: true } : x)); // bolognese: beef
  const members = fam.members.map((m) => ({ ...m, diet: 'veg' as const }));
  const t = generatePlan(input(members, fam.hh, 5, prev)).find((x) => x.id === target.id)!;
  assert(t.r !== 'd1');
});
Deno.test('optimiser beats random: final score <= starting score', () => {
  const d = generatePlanDetailed(input(undefined, undefined, 3));
  assert(d.finalScore <= d.startScore);
});
Deno.test('validatePlan flags a slot after an allergy is added', () => {
  const s = generatePlan(input());
  const dinner = s.find((x) => x.meal === 'dinner')!;
  const tags = new Set(RM.get(dinner.r!)!.items.flatMap(([i]) => ings.get(i)!.tags));
  const a = ALLERGENS.find((x) => tags.has(x)) ?? 'gluten';
  const forced = s.map((x) => (x.id === dinner.id ? { ...x, r: tags.has(a) ? dinner.r : 'd1' } : x));
  const members = fam.members.map((m) => (m.name === 'Mia' ? { ...m, allergies: [tags.has(a) ? a : 'gluten'] } : m));
  const v = validatePlan(forced, MM(members), RM, ings);
  assert(v.some((x) => x.slotId === dinner.id && x.memberId === 'm-mia' && x.reason === 'allergen'));
});
Deno.test('validatePlan flags unknown and unsafe recipes', () => {
  const s = generatePlan(input());
  const x = s.find((y) => y.meal === 'lunch')!;
  const v1 = validatePlan(s.map((y) => (y.id === x.id ? { ...y, r: 'nope' } : y)), MM(fam.members), RM, ings);
  assert(v1.some((y) => y.reason === 'unknown_recipe'));
  const bad = new Map(RM); bad.set('bad', { ...RM.get('l1')!, id: 'bad', items: [['zzz', 1]] });
  const v2 = validatePlan(s.map((y) => (y.id === x.id ? { ...y, r: 'bad' } : y)), MM(fam.members), bad, ings);
  assert(v2.some((y) => y.reason === 'unsafe_recipe'));
});
Deno.test('fixed items are kept even if hidden', () => {
  const s = generatePlan(input(fam.members, { ...fam.hh, hidden: ['b1'] }));
  assert(s.filter((x) => x.who[0] === 'm-leo' && x.meal === 'breakfast').every((x) => x.r === 'b1'));
});
Deno.test('one plan for the sample family runs in under 1500 ms', () => {
  const t = performance.now();
  generatePlan(input(undefined, undefined, 11));
  assert(performance.now() - t < 1500);
});
