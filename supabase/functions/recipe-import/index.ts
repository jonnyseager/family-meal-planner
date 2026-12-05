// Reads a recipe web page and returns only the recipe: name, servings, time, ingredient lines, method.
// It never returns the page itself, so it can't be used as a general web proxy. It stores nothing.
const ALLOW = [/^https:\/\/jonnyseager\.github\.io$/, /^http:\/\/localhost(:\d+)?$/, /\.claudeusercontent\.com$/, /^https:\/\/claude\.ai$/];
const cors = (origin: string | null) => ({
  "Access-Control-Allow-Origin": origin && ALLOW.some((r) => r.test(origin)) ? origin : "https://jonnyseager.github.io",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "content-type",
  "Vary": "Origin",
});
const json = (body: unknown, status: number, origin: string | null) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(origin), "Content-Type": "application/json" } });

function blockedHost(h: string) {
  h = h.toLowerCase();
  if (h === "localhost" || h.endsWith(".local") || h.endsWith(".internal") || !h.includes(".")) return true;
  if (/^\d+\.\d+\.\d+\.\d+$/.test(h)) return true; // no raw IPs at all
  if (h.includes(":") || h.startsWith("[")) return true; // no IPv6 literals
  return false;
}
const ent = (s: string) =>
  s.replace(/<[^>]*>/g, " ").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#0?39;|&apos;|&#x27;/g, "'")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&#(\d+);/g, (_, n) => String.fromCharCode(+n))
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCharCode(parseInt(n, 16))).replace(/\s+/g, " ").trim();

function findRecipe(node: any): any {
  if (!node || typeof node !== "object") return null;
  if (Array.isArray(node)) { for (const n of node) { const r = findRecipe(n); if (r) return r; } return null; }
  const t = node["@type"];
  if (t === "Recipe" || (Array.isArray(t) && t.includes("Recipe"))) return node;
  for (const k of ["@graph", "mainEntity", "itemListElement"]) { const r = findRecipe(node[k]); if (r) return r; }
  return null;
}
function steps(x: any): string[] {
  if (!x) return [];
  if (typeof x === "string") return [ent(x)];
  if (Array.isArray(x)) return x.flatMap(steps);
  if (x["@type"] === "HowToSection") return steps(x.itemListElement);
  if (x.text) return [ent(String(x.text))];
  if (x.name) return [ent(String(x.name))];
  return [];
}
function servings(y: any): number | null {
  const v = Array.isArray(y) ? y.join(" ") : String(y ?? "");
  const m = v.match(/\d+/);
  return m ? Math.min(40, +m[0]) || null : null;
}
function minutes(d: any): number | null {
  const m = String(d ?? "").match(/P(?:\d+D)?T?(?:(\d+)H)?(?:(\d+)M)?/i);
  if (!m || (!m[1] && !m[2])) return null;
  return (+(m[1] || 0)) * 60 + (+(m[2] || 0));
}

Deno.serve(async (req) => {
  const origin = req.headers.get("Origin");
  if (req.method === "OPTIONS") return new Response(null, { headers: cors(origin) });
  if (req.method !== "GET") return json({ error: "method" }, 405, origin);
  let u: URL;
  try { u = new URL(new URL(req.url).searchParams.get("url") || ""); } catch { return json({ error: "bad_url" }, 400, origin); }
  if (!/^https?:$/.test(u.protocol) || blockedHost(u.hostname)) return json({ error: "bad_url" }, 400, origin);
  let html = "";
  try {
    const ctl = new AbortController(); const timer = setTimeout(() => ctl.abort(), 10000);
    const res = await fetch(u, { signal: ctl.signal, redirect: "follow", headers: {
      "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Safari/537.36",
      "Accept": "text/html,application/xhtml+xml", "Accept-Language": "en-GB,en;q=0.9" } });
    clearTimeout(timer);
    if (blockedHost(new URL(res.url).hostname)) return json({ error: "bad_url" }, 400, origin);
    if (!res.ok) return json({ error: "fetch_failed", status: res.status }, 502, origin);
    const reader = res.body!.getReader(); const dec = new TextDecoder(); let size = 0;
    while (true) { const { done, value } = await reader.read(); if (done) break; size += value.length; html += dec.decode(value, { stream: true }); if (size > 4_000_000) { reader.cancel(); break; } }
  } catch { return json({ error: "fetch_failed" }, 502, origin); }

  let recipe: any = null;
  for (const m of html.matchAll(/<script[^>]*type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)) {
    try { recipe = findRecipe(JSON.parse(m[1].trim().replace(/[\u0000-\u001f]+/g, " "))); } catch { /* skip broken block */ }
    if (recipe) break;
  }
  if (!recipe) return json({ error: "no_recipe" }, 422, origin);
  const ing = (recipe.recipeIngredient || recipe.ingredients || []);
  return json({
    name: ent(String(recipe.name || "")).slice(0, 120),
    servings: servings(recipe.recipeYield),
    minutes: minutes(recipe.totalTime) ?? ((minutes(recipe.prepTime) || 0) + (minutes(recipe.cookTime) || 0) || null),
    ingredients: (Array.isArray(ing) ? ing : [ing]).map((s: any) => ent(String(s))).filter(Boolean).slice(0, 60),
    method: steps(recipe.recipeInstructions).filter(Boolean).slice(0, 40),
    source: u.toString(),
  }, 200, origin);
});
