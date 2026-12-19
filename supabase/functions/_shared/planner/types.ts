// Shared planner types. Ported from the concept web build (index.html). No runtime imports.
export type Meal = 'breakfast' | 'lunch' | 'dinner' | 'snack';
export type SharedMeal = 'breakfast' | 'lunch' | 'dinner';
export type AgeBand = 't' | 'y' | 'c' | 'o' | 'a';

export interface Member {
  id: string;
  name: string;
  age: AgeBand;
  diet: 'all' | 'veg';
  allergies: string[];
  dislikes: string;
  sched: { breakfast: boolean[]; lunch: boolean[]; dinner: boolean[]; snacks: number[] };
  fixed: { breakfast: string; lunch: string; dinner: string; snack: string };
}

export interface Ingredient {
  id: string;
  name: string;
  unit: '' | 'g' | 'ml';
  pack: number;
  price: number;
  aisle: number;
  fresh: boolean;
  tags: string[];
  staple: boolean;
}

export interface Recipe {
  id: string;
  name: string;
  meal: Meal;
  mins: number;
  items: [string, number][];
  method: string;
  xtags: string[];
}

export interface Slot {
  id: string;
  d: number;
  meal: Meal;
  who: string[];
  p: number;
  r: string | null;
  locked: boolean;
  fixed: boolean;
  o: string[]; // safe options for this slot, kept so swaps work offline
}

export interface Household {
  together: Record<SharedMeal, boolean>;
  splits: Record<string, boolean>;
  budget: number;
  shop: string | null;
  hidden: string[];
}

export const MEALS: SharedMeal[] = ['breakfast', 'lunch', 'dinner'];
export const ALLERGENS = ['gluten', 'dairy', 'egg', 'fish', 'nuts', 'sesame', 'soy'] as const;
