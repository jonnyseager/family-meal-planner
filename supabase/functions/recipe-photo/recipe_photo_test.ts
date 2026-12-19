import { assertEquals } from "jsr:@std/assert@1";
import { handle, type Deps, MAX_BYTES } from "./handlers.ts";

function fake(opts: { body?: Uint8Array; type?: string } = {}) {
  const store = new Map<string, Uint8Array>();
  const paths = new Map<string, string>();
  const recipes: Record<string, string | null> = { b1: null, own1: "hh-1" };
  const deps: Deps = {
    checkKey: async (k) => k === "good",
    getRecipe: async (id) => (id in recipes ? { id, household_id: recipes[id] } : null),
    list: async (prefix) => [...store.keys()].filter((k) => k.startsWith(prefix)),
    put: async (path, bytes) => { if (store.has(path)) throw new Error("overwrite"); store.set(path, bytes); },
    setImagePath: async (id, path) => { paths.set(id, path); },
    fetch: async () => new Response((opts.body ?? new Uint8Array([1, 2, 3])) as BodyInit, { headers: { "content-type": opts.type ?? "image/png" } }),
  };
  return { deps, store, paths };
}
const call = (deps: Deps, body: unknown, key = "good") =>
  handle(new Request("http://x/recipe-photo", { method: "POST", headers: key ? { "x-admin-key": key } : {}, body: JSON.stringify(body) }), deps);
const up = (id: string) => ({ action: "upload", recipe_id: id, source_url: "https://drive.google.com/uc?export=download&id=abc" });

Deno.test("no or wrong admin key returns 401", async () => {
  const { deps } = fake();
  assertEquals((await call(deps, up("b1"), "")).status, 401);
  assertEquals((await call(deps, up("b1"), "bad")).status, 401);
});

Deno.test("unknown recipe returns 404", async () => {
  assertEquals((await call(fake().deps, up("zz"))).status, 404);
});

Deno.test("household recipe returns 403", async () => {
  assertEquals((await call(fake().deps, up("own1"))).status, 403);
});

Deno.test("non-image content-type returns 415", async () => {
  assertEquals((await call(fake({ type: "text/html" }).deps, up("b1"))).status, 415);
});

Deno.test("body over 8 MB returns 413", async () => {
  assertEquals(MAX_BYTES, 8 * 1024 * 1024);
  assertEquals((await call(fake({ body: new Uint8Array(MAX_BYTES + 1) }).deps, up("b1"))).status, 413);
});

Deno.test("second upload of the same recipe gets a new path", async () => {
  const { deps, store } = fake();
  assertEquals(await (await call(deps, up("b1"))).json(), { path: "pending/b1-1.png" });
  assertEquals(await (await call(deps, up("b1"))).json(), { path: "pending/b1-2.png" });
  assertEquals(store.size, 2);
});

Deno.test("jpeg upload keeps a jpg extension and b10 does not count as b1", async () => {
  const { deps } = fake({ type: "image/jpeg" });
  await call(deps, up("b1"));
  const r = await call(deps, { ...up("b1") });
  assertEquals(await r.json(), { path: "pending/b1-2.jpg" });
});

Deno.test("approve sets image_path only for an uploaded path under pending/<id>-", async () => {
  const { deps, paths } = fake();
  await call(deps, up("b1"));
  assertEquals((await call(deps, { action: "approve", recipe_id: "b1", path: "pending/b10-1.png" })).status, 400);
  assertEquals((await call(deps, { action: "approve", recipe_id: "b1", path: "../products/x.png" })).status, 400);
  assertEquals((await call(deps, { action: "approve", recipe_id: "b1", path: "pending/b1-9.png" })).status, 400);
  const ok = await call(deps, { action: "approve", recipe_id: "b1", path: "pending/b1-1.png" });
  assertEquals(await ok.json(), { image_path: "pending/b1-1.png" });
  assertEquals(paths.get("b1"), "pending/b1-1.png");
});

Deno.test("unknown action returns 400", async () => {
  assertEquals((await call(fake().deps, { action: "delete", recipe_id: "b1" })).status, 400);
});

const b64 = (u: Uint8Array) => btoa(String.fromCharCode(...u));
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1]);
const WEBP = new Uint8Array([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, 1]);
const upB64 = (id: string, data: string) => ({ action: "upload", recipe_id: id, image_b64: data });

Deno.test("image_b64 upload sniffs the type from the bytes", async () => {
  const { deps, store } = fake();
  assertEquals(await (await call(deps, upB64("b1", b64(JPEG)))).json(), { path: "pending/b1-1.jpg" });
  assertEquals(await (await call(deps, upB64("b1", b64(PNG)))).json(), { path: "pending/b1-2.png" });
  assertEquals(await (await call(deps, upB64("b1", b64(WEBP)))).json(), { path: "pending/b1-3.webp" });
  assertEquals(store.get("pending/b1-1.jpg"), JPEG);
});

Deno.test("image_b64 that is not an image returns 415, bad base64 returns 400", async () => {
  assertEquals((await call(fake().deps, upB64("b1", b64(new TextEncoder().encode("<html>"))))).status, 415);
  assertEquals((await call(fake().deps, upB64("b1", "!!not base64!!"))).status, 400);
});

Deno.test("image_b64 over 8 MB returns 413", async () => {
  const big = new Uint8Array(MAX_BYTES + 1); big.set(JPEG);
  let s = ""; for (let i = 0; i < big.length; i += 0x8000) s += String.fromCharCode(...big.subarray(i, i + 0x8000));
  assertEquals((await call(fake().deps, upB64("b1", btoa(s)))).status, 413);
});

Deno.test("image_b64 is refused for a household recipe", async () => {
  assertEquals((await call(fake().deps, upB64("own1", b64(JPEG)))).status, 403);
});
