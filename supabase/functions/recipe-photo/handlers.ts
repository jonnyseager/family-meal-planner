// Admin-only: stores a recipe photo (from source_url, or image_b64 bytes) into the recipe-photos bucket under a new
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
// Type comes from the file's own first bytes, never from what the caller claims.
export function sniff(b: Uint8Array): string | null {
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "image/jpeg";
  if (b.length >= 8 && [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a].every((v, i) => b[i] === v)) return "image/png";
  if (b.length >= 12 && String.fromCharCode(...b.subarray(0, 4)) === "RIFF" && String.fromCharCode(...b.subarray(8, 12)) === "WEBP") return "image/webp";
  return null;
}
const versionOf = (id: string, path: string) => Number(path.match(new RegExp(`^pending/${id}-(\\d+)\\.[a-z]+$`))?.[1] ?? 0);

export async function handle(req: Request, d: Deps): Promise<Response> {
  if (req.method !== "POST") return err(405, "method");
  const key = req.headers.get("x-admin-key") ?? "";
  if (!key || !(await d.checkKey(key))) return err(401, "unauthorised");
  let body: { action?: string; recipe_id?: string; source_url?: string; image_b64?: string; path?: string };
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

  let bytes: Uint8Array;
  let type: string;
  if (typeof body.image_b64 === "string") {
    if (body.image_b64.length > Math.ceil(MAX_BYTES / 3) * 4 + 4) return err(413, "too_large");
    try { bytes = Uint8Array.from(atob(body.image_b64), (c) => c.charCodeAt(0)); } catch { return err(400, "bad_image_b64"); }
    if (bytes.length > MAX_BYTES) return err(413, "too_large");
    const t = sniff(bytes);
    if (!t) return err(415, "not_an_image");
    type = t;
  } else {
    let src: URL;
    try { src = new URL(body.source_url ?? ""); } catch { return err(400, "bad_source_url"); }
    if (src.protocol !== "https:") return err(400, "bad_source_url");
    const res = await d.fetch(src, { redirect: "follow" });
    if (!res.ok) return err(502, `source_${res.status}`);
    type = (res.headers.get("content-type") ?? "").split(";")[0].trim();
    if (!EXT[type]) return err(415, "not_an_image");
    if (Number(res.headers.get("content-length") ?? 0) > MAX_BYTES) return err(413, "too_large");
    bytes = new Uint8Array(await res.arrayBuffer());
    if (bytes.length > MAX_BYTES) return err(413, "too_large");
  }
  const ext = EXT[type];
  const n = Math.max(0, ...existing.map((p) => versionOf(id, p))) + 1;
  const path = `pending/${id}-${n}.${ext}`;
  await d.put(path, bytes, type);
  return json({ path });
}
