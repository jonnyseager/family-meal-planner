// Test fixtures: the concept's sample family and the built-in seed data.
import seedData from '../../../../scripts/seed.json' with { type: 'json' };
import type { Household, Ingredient, Member, Recipe } from './types.ts';

const wk = <T>(v: T, we: T = v): T[] => [0, 1, 2, 3, 4, 5, 6].map((i) => (i < 5 ? v : we));
const mem = (id: string, name: string, age: Member['age'], o: Partial<Member> = {}): Member => ({
  id, name, age, diet: 'all', allergies: [], dislikes: '',
  sched: { breakfast: wk(true), lunch: wk(true), dinner: wk(true), snacks: wk(1) },
  fixed: { breakfast: '', lunch: '', dinner: '', snack: '' },
  ...o,
});

export function sampleFamily(): { members: Member[]; hh: Household } {
  const kid = { sched: { breakfast: wk(true), lunch: wk(false, true), dinner: wk(true), snacks: wk(2) } };
  return {
    members: [
      mem('m-sam', 'Sam', 'a'),
      mem('m-alex', 'Alex', 'a', { dislikes: 'mushrooms', sched: { breakfast: wk(true), lunch: wk(false, true), dinner: wk(true), snacks: wk(1) } }),
      mem('m-mia', 'Mia', 'c', { ...kid, dislikes: 'salmon' }),
      mem('m-leo', 'Leo', 'y', { ...kid, fixed: { breakfast: 'b1', lunch: '', dinner: '', snack: '' } }),
    ],
    hh: { together: { breakfast: false, lunch: false, dinner: true }, splits: {}, budget: 70, shop: 'Tesco', hidden: [] },
  };
}

export function seed(): { ingredients: Ingredient[]; recipes: Recipe[] } {
  return structuredClone(seedData) as unknown as { ingredients: Ingredient[]; recipes: Recipe[] };
}
