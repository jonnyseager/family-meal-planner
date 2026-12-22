import { assert, assertAlmostEquals, assertEquals } from "jsr:@std/assert@1";
import { contrastRatio, failures, type Tokens } from "./check-contrast.ts";

const tokens: Tokens = JSON.parse(await Deno.readTextFile(new URL("./tokens.json", import.meta.url)));

Deno.test("contrast of #000000 on #FFFFFF is 21", () => {
  assertAlmostEquals(contrastRatio("#000000", "#FFFFFF"), 21, 0.001);
  assertAlmostEquals(contrastRatio("#FFFFFF", "#000000"), 21, 0.001);
  assertAlmostEquals(contrastRatio("#777777", "#777777"), 1, 0.001);
});

Deno.test("every text pair reaches 4.5 in light and dark", () => {
  assertEquals(failures(tokens).filter((f) => f.use === "text"), []);
});

Deno.test("every large pair reaches 3", () => {
  assertEquals(failures(tokens).filter((f) => f.use === "large"), []);
});

Deno.test("every color has both light and dark", () => {
  for (const [name, c] of Object.entries(tokens.color)) {
    assert(/^#[0-9A-F]{6}$/.test(c.light) && /^#[0-9A-F]{6}$/.test(c.dark), name);
  }
  for (const p of tokens.pairs) assert(p.fg in tokens.color && p.bg in tokens.color, `${p.fg} on ${p.bg}`);
});

Deno.test("failures reports a failing pair", () => {
  const t: Tokens = { color: { a: { light: "#777777", dark: "#000000" }, b: { light: "#888888", dark: "#FFFFFF" } }, pairs: [{ fg: "a", bg: "b", use: "text" }] };
  assertEquals(failures(t).map((f) => f.mode), ["light"]);
});

Deno.test("errors on the plain background are checked", async () => {
  const t = JSON.parse(await Deno.readTextFile(new URL("./tokens.json", import.meta.url)));
  assert(t.pairs.some((p: { fg: string; bg: string; use: string }) =>
    p.fg === "danger" && p.bg === "background" && p.use === "text"));
});
