import { assert, assertEquals } from "jsr:@std/assert@1";
import { buildPrompts } from "./build-prompts.ts";

const seed = await Deno.readTextFile(new URL("../../supabase/migrations/20261219000200_seed_builtin.sql", import.meta.url));
const template = "Photo of {dish}. STYLE. Show only these ingredients: {ingredients}. {extras}No text, logos, hands or packaging.";
const prompts = buildPrompts(seed, template);
const byId = (id: string) => prompts.find((p) => p.id === id)!;

Deno.test("returns 44 prompts with unique ids and file names", () => {
  assertEquals(prompts.length, 44);
  assertEquals(new Set(prompts.map((p) => p.id)).size, 44);
  assertEquals(new Set(prompts.map((p) => p.fileName)).size, 44);
  assertEquals(byId("b1").fileName, "b1.png");
});

Deno.test("each prompt names every ingredient of its recipe", () => {
  const b1 = byId("b1");
  for (const n of ["Porridge oats", "Milk", "Bananas"]) assert(b1.prompt.includes(n), n);
  for (const p of prompts) for (const n of p.ingredients) assert(p.prompt.includes(n), `${p.id} ${n}`);
  assert(prompts.every((p) => p.ingredients.length > 0));
});

Deno.test("each prompt forbids extras", () => {
  for (const p of prompts) {
    assert(p.prompt.includes("Show only these ingredients"), p.id);
    assert(p.prompt.includes("No text, logos, hands or packaging"), p.id);
    assert(!p.prompt.includes("{"), p.id);
  }
});

Deno.test("a recipe without nuts says no nuts or seeds", () => {
  const free = prompts.filter((p) => !p.nuts);
  assert(free.length > 30);
  for (const p of free) assert(p.prompt.includes("No nuts or seeds"), p.id);
});

Deno.test("a recipe with nuts does not forbid them", () => {
  const nutty = prompts.filter((p) => p.nuts);
  assert(nutty.some((p) => p.id === "b6"), "peanut butter toast has nuts");
  for (const p of nutty) assert(!p.prompt.includes("No nuts or seeds"), p.id);
});
