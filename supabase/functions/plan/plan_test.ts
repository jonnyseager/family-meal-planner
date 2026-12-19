import { assert, assertEquals } from 'jsr:@std/assert@1';
import { handle, type PlanData, weekStartFor } from './handlers.ts';
import { sampleFamily, seed } from '../_shared/planner/fixtures.ts';

const base = (): PlanData => {
  const { ingredients, recipes } = seed();
  const f = sampleFamily();
  return { members: f.members, hh: f.hh, recipes, ingredients, overrides: {}, picks: {}, catalog: null, plan: null,
    today: new Date('2026-12-19T12:00:00Z'), seed: 1 };
};
const withPlan = (d: PlanData) => {
  const r = handle(d, { action: 'generate' });
  return { ...d, plan: r.body.plan } as PlanData;
};

Deno.test('week starts next Monday, or today on a Monday', () => {
  assertEquals(weekStartFor(new Date('2026-12-19T12:00:00Z')), '2026-12-21'); // Saturday
  assertEquals(weekStartFor(new Date('2026-12-20T12:00:00Z')), '2026-12-21'); // Sunday
  assertEquals(weekStartFor(new Date('2026-12-21T12:00:00Z')), '2026-12-21'); // Monday
});
Deno.test('generate returns slots, list and version 1 for a new household', () => {
  const r = handle(base(), { action: 'generate' });
  assertEquals(r.status, 200);
  assertEquals(r.body.plan.version, 1);
  assertEquals(r.body.plan.weekStart, '2026-12-21');
  assert(r.body.plan.slots.length > 0 && r.body.plan.list.total > 0);
  assertEquals(r.write!.expectedVersion, null);
});
Deno.test('generate on an existing plan bumps the version and expects the old one', () => {
  const d = withPlan(base());
  const r = handle({ ...d, seed: 2 }, { action: 'generate' });
  assertEquals([r.body.plan.version, r.write!.expectedVersion], [2, 1]);
});
Deno.test('set_slot with a recipe outside the slot options -> 422 not_an_option', () => {
  const d = withPlan(base());
  const s = d.plan!.slots.find((x) => x.meal === 'dinner')!;
  const r = handle(d, { action: 'set_slot', slotId: s.id, recipeId: 'b1', locked: true, version: 1 });
  assertEquals([r.status, r.body.error], [422, 'not_an_option']);
});
Deno.test('set_slot swaps and locks a meal', () => {
  const d = withPlan(base());
  const s = d.plan!.slots.find((x) => x.meal === 'dinner')!;
  const other = s.o.find((o) => o !== s.r)!;
  const r = handle(d, { action: 'set_slot', slotId: s.id, recipeId: other, locked: true, version: 1 });
  const t = r.body.plan.slots.find((x: { id: string }) => x.id === s.id);
  assertEquals([r.status, t.r, t.locked, r.body.plan.version], [200, other, true, 2]);
});
Deno.test('set_slot with an old version -> 409 with current plan', () => {
  const d = withPlan(base());
  const s = d.plan!.slots.find((x) => x.meal === 'dinner')!;
  const r = handle(d, { action: 'set_slot', slotId: s.id, recipeId: s.r, locked: true, version: 0 });
  assertEquals([r.status, r.body.error, r.body.plan.version], [409, 'version_conflict', 1]);
  assertEquals(r.write, undefined);
});
Deno.test('set_slot refuses a recipe that became unsafe after an allergy was added', () => {
  const d = withPlan(base());
  const s = d.plan!.slots.find((x) => x.meal === 'dinner' && x.o.includes('d9'))!; // macaroni cheese: gluten, dairy
  const members = d.members.map((m) => (m.name === 'Mia' ? { ...m, allergies: ['dairy'] } : m));
  const r = handle({ ...d, members }, { action: 'set_slot', slotId: s.id, recipeId: 'd9', locked: true, version: 1 });
  assertEquals([r.status, r.body.error], [422, 'not_an_option']);
});
Deno.test('fixed slots cannot be changed', () => {
  const d = withPlan(base());
  const s = d.plan!.slots.find((x) => x.fixed)!;
  const r = handle(d, { action: 'set_slot', slotId: s.id, recipeId: null, locked: false, version: 1 });
  assertEquals([r.status, r.body.error], [422, 'fixed_slot']);
});
Deno.test('split creates a solo slot and leaves other days untouched', () => {
  const d = withPlan(base());
  const r = handle(d, { action: 'split', slotKey: '2-dinner-m-mia', on: true, version: 1 });
  assertEquals(r.status, 200);
  const slots = r.body.plan.slots as { id: string; d: number; meal: string; r: string; who: string[] }[];
  assertEquals(slots.filter((x) => x.d === 2 && x.meal === 'dinner').length, 2);
  const before = new Map(d.plan!.slots.map((x) => [x.id, x.r]));
  assert(slots.filter((x) => x.d !== 2).every((x) => before.get(x.id) === x.r));
  assertEquals(r.write!.splits!['2-dinner-m-mia'], true);
});
Deno.test('generate refuses to save when validation fails -> 422 unsafe_plan', () => {
  const d = base();
  // A fixed item is only honoured when safe, so force an unsafe recipe by lying about tags after slot building:
  const r = handle(d, { action: 'generate' }, (slots) => slots.map((s, i) => (i === 0 ? { ...s, r: 'nope' } : s)));
  assertEquals([r.status, r.body.error], [422, 'unsafe_plan']);
  assertEquals(r.write, undefined);
});
Deno.test('refresh_list recomputes the list with new prices', () => {
  const d = withPlan(base());
  const r = handle({ ...d, overrides: { ric: { price: 50 } } }, { action: 'refresh_list', version: 1 });
  assert(r.body.plan.list.total > d.plan!.list.total);
});
Deno.test('actions on a household with no plan -> 404 no_plan', () => {
  const r = handle(base(), { action: 'refresh_list', version: 1 });
  assertEquals([r.status, r.body.error], [404, 'no_plan']);
});
