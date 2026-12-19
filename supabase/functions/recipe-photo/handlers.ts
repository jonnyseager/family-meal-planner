// Admin-only: copies a recipe photo into the recipe-photos bucket under a new
// versioned pending path (never overwriting), and approves one by setting
// recipes.image_path. Built-in recipes only.
export const MAX_BYTES = 8 * 1024 * 1024;
const EXT: Record<string, string> = { "image/png": "png", "image/jpeg": "jpg", "image/webp": "webp" };

export type Deps = {
  checkKey: (key: string) => Promise<boolean>;
  getRecipe: (id: string) => Promise<{ id: string; household_id: string | null } | null>;
  list: (prefix: string) => Promise<string[]>;
  put: (path: string, bytes: Uint8Array, contentType: string) => Promise<void>;
  setImagePath: (id: string, path: string) => Promise<void>;
  fetch: typeof fetch;
};

const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { "content-type": "application/json" } });
const err = (s: number, error: string) => json({ error }, s);
const versionOf = (id: string, path: string) => Number(path.match(new RegExp(`^pending/${id}-(\\d+)\\.[a-z]+$`))?.[1] ?? 0);

export async function handle(req: Request, d: Deps): Promise<Response> {
  if (req.method !== "POST") return err(405, "method");
  const key = req.headers.get("x-admin-key") ?? "";
  if (!key || !(await d.checkKey(key))) return err(401, "unauthorised");
  let body: { action?: string; recipe_id?: string; source_url?: string; path?: string };
  try { body = await req.json(); } catch { return err(400, "bad_json"); }
  const id = body.recipe_id ?? "";
  if (!/^[a-z0-9]+$/.test(id)) return err(400, "bad_recipe_id");
  if (body.action !== "upload" && body.action !== "approve") return err(400, "bad_action");
  const recipe = await d.getRecipe(id);
  if (!recipe) return err(404, "no_recipe");
  if (recipe.household_id !== null) return err(403, "not_builtin");
  const existing = await d.list(`pending/${id}-`);

  if (body.action === "approve") {
    const path = body.path ?? "";
    if (!versionOf(id, path) || !existing.includes(path)) return err(400, "bad_path");
    await d.setImagePath(id, path);
    return json({ image_path: path });
  }

  let src: URL;
  try { src = new URL(body.source_url ?? ""); } catch { return err(400, "bad_source_url"); }
  if (src.protocol !== "https:") return err(400, "bad_source_url");
  const res = await d.fetch(src, { redirect: "follow" });
  if (!res.ok) return err(502, `source_${res.status}`);
  const type = (res.headers.get("content-type") ?? "").split(";")[0].trim();
  const ext = EXT[type];
  if (!ext) return err(415, "not_an_image");
  if (Number(res.headers.get("content-length") ?? 0) > MAX_BYTES) return err(413, "too_large");
  const bytes = new Uint8Array(await res.arrayBuffer());
  if (bytes.length > MAX_BYTES) return err(413, "too_large");
  const n = Math.max(0, ...existing.map((p) => versionOf(id, p))) + 1;
  const path = `pending/${id}-${n}.${ext}`;
  await d.put(path, bytes, type);
  return json({ path });
}
