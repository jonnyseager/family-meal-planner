import { assert, assertEquals } from "jsr:@std/assert@1";
import { failures, type Tokens } from "./check-contrast.ts";
import { swiftTokens } from "./gen-swift-tokens.ts";

const tokens: Tokens = JSON.parse(await Deno.readTextFile(new URL("./tokens.json", import.meta.url)));

Deno.test("Swift tokens carry brand in light and dark", () => {
  const out = swiftTokens(tokens);
  assert(out.includes("static let brand"));
  assert(out.includes("1E3F2E"));
  assert(out.includes("8FC7A5"));
});

Deno.test("Swift tokens declare every colour key exactly once", () => {
  // Palette only: Radius also has names such as card.
  const out = swiftTokens(tokens).split("enum Radius")[0];
  for (const key of Object.keys(tokens.color)) {
    assertEquals(out.match(new RegExp(`static let ${key}\\b`, "g"))?.length, 1, key);
  }
});

Deno.test("committed Tokens.swift matches the generator", async () => {
  const committed = await Deno.readTextFile(new URL("../ios/MealPlanner/Design/Tokens.swift", import.meta.url));
  assertEquals(committed, swiftTokens(tokens));
});

Deno.test("generator tokens pass contrast", () => {
  assertEquals(failures(tokens), []);
});
