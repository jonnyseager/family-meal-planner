// Admin-only: starts Apify supermarket runs, ingests results into `products`,
// and copies product photos into the public `products` storage bucket.
// Auth: header x-admin-key, checked against a sha256 hash in table admin_keys.
import { createClient } from "jsr:@supabase/supabase-js@2";

const ACTOR = "yappman~uk-supermarket-price-scraper";
const SHOPS = ["tesco", "sainsburys", "asda", "aldi", "morrisons"];
const PER_RUN_CAP_USD = 0.14;
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const TOKEN = Deno.env.get("APIFY_TOKEN") ?? "";
const api = (p: string) => `https://api.apify.com/v2${p}${p.includes("?") ? "&" : "?"}token=${TOKEN}`;
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { "content-type": "application/json" } });

async function sha(s: string) {
  const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function smallImage(u: string | null): string | null {
  if (!u) return null;
  if (u.includes("digitalcontent.api.tesco.com")) return u.split("?")[0] + "?h=300&w=300";
  if (u.includes("aldi.cx")) return u.replace(/scaleWidth\/\d+/, "scaleWidth/300");
  if (u.includes("groceries.morrisons.com")) return u.replace(/\/\d+x\d+\.jpg/, "/300x300.jpg");
  return u;
}

async function start(max: number, since: string) {
  const { data: rules } = await db.from("ing_rules").select("ing,q");
  const { data: runs } = await db.from("product_runs").select("ing").gte("created_at", since);
  const done = new Set((runs ?? []).map((r) => r.ing));
  const todo = (rules ?? []).filter((r) => !done.has(r.ing)).slice(0, max);
  const out = [];
  for (const r of todo) {
    const input = { retailers: SHOPS, mode: "search", queries: [r.q], maxItems: 50 };
    const res = await fetch(api(`/acts/${ACTOR}/runs?memory=512&timeout=600&maxTotalChargeUsd=${PER_RUN_CAP_USD}`), {
      method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(input),
    });
    const j = await res.json();
    if (!res.ok) { out.push({ ing: r.ing, error: j?.error?.message ?? res.status }); break; }
    await db.from("product_runs").insert({ ing: r.ing, run_id: j.data.id, dataset_id: j.data.defaultDatasetId, status: j.data.status });
    out.push({ ing: r.ing, run: j.data.id });
  }
  return { started: out, remaining: (rules ?? []).length - done.size - out.length };
}

async function poll() {
  const { data: runs } = await db.from("product_runs").select("id,run_id").not("status", "in", "(SUCCEEDED,FAILED,ABORTED,TIMED-OUT)");
  const out: Record<string, number> = {};
  for (const r of runs ?? []) {
    const j = await (await fetch(api(`/actor-runs/${r.run_id}`))).json();
    const st = j?.data?.status ?? "UNKNOWN";
    await db.from("product_runs").update({ status: st }).eq("id", r.id);
    out[st] = (out[st] ?? 0) + 1;
  }
  return out;
}

async function ingest(max: number) {
  const { data: runs } = await db.from("product_runs").select("id,ing,dataset_id").eq("status", "SUCCEEDED").is("ingested_at", null).limit(max);
  const out = [];
  for (const r of runs ?? []) {
    const items = await (await fetch(api(`/datasets/${r.dataset_id}/items?clean=true&limit=500`))).json();
    if (!Array.isArray(items)) { out.push({ ing: r.ing, error: "bad dataset" }); continue; }
    const rank: Record<string, number> = {};
    const rows = items.filter((p) => p.retailer && p.retailerProductId && p.name && p.price != null).map((p) => ({
      retailer: p.retailer, rid: String(p.retailerProductId), ing: r.ing, name: p.name, brand: p.brand ?? null,
      pack_size: p.packSize ?? null, price: p.price, loyalty_price: p.loyaltyPrice ?? null, was_price: p.wasPrice ?? null,
      promo: p.promotionText ?? null, unit_kg: p.unitPriceGbpPerKg ?? null, unit_l: p.unitPriceGbpPerLitre ?? null,
      unit_each: p.unitPriceGbpPerEach ?? null, std_measure: p.unitPriceStdMeasure ?? null, url: p.url ?? null,
      image_src: smallImage(p.imageUrl ?? null), rank: (rank[p.retailer] = (rank[p.retailer] ?? 0) + 1),
      scraped_at: p.scrapedAt ?? null, updated_at: new Date().toISOString(),
    }));
    // dedupe within the batch on the primary key
    const seen = new Map(rows.map((x) => [`${x.retailer}|${x.rid}`, x]));
    const { error } = await db.from("products").upsert([...seen.values()], { onConflict: "retailer,rid,ing" });
    if (error) { out.push({ ing: r.ing, error: error.message }); continue; }
    await db.from("product_runs").update({ ingested_at: new Date().toISOString(), rows: seen.size }).eq("id", r.id);
    out.push({ ing: r.ing, rows: seen.size });
  }
  return out;
}

async function images(max: number) {
  const { data: rows } = await db.from("products").select("retailer,rid,ing,image_src").eq("ok", true).is("image_path", null).not("image_src", "is", null).limit(max);
  let ok = 0, fail = 0;
  await Promise.all((rows ?? []).map(async (p) => {
    try {
      const res = await fetch(p.image_src!, { headers: { "user-agent": "Mozilla/5.0" } });
      if (!res.ok) throw new Error(String(res.status));
      const type = res.headers.get("content-type") ?? "image/jpeg";
      const ext = type.includes("png") ? "png" : type.includes("webp") ? "webp" : "jpg";
      const path = `${p.retailer}/${p.rid.replace(/[^a-zA-Z0-9_-]/g, "_")}.${ext}`;
      const { error } = await db.storage.from("products").upload(path, await res.arrayBuffer(), { contentType: type, upsert: true });
      if (error) throw error;
      await db.from("products").update({ image_path: path }).eq("retailer", p.retailer).eq("rid", p.rid);
      ok++;
    } catch { fail++; await db.from("products").update({ image_path: "" }).eq("retailer", p.retailer).eq("rid", p.rid).eq("ing", p.ing); }
  }));
  const { count } = await db.from("products").select("*", { count: "exact", head: true }).eq("ok", true).is("image_path", null).not("image_src", "is", null);
  return { ok, fail, left: count };
}


const GLOBAL_EXC = /\b(soup|pies?|ready meal|baby food|months?|\d+m\+|pouch|smoothie|crisps|snacks?|cakes?|muffins?|pizza|treats?|dog|cat|mug|bottle|wipes|tonic|wine|formula|multivitamin|flavou?r(ed)?|marinated|infused|battered|plant[- ]based|kit|quiche|pasty|tarts?|sandwich|lunchbox|cookies|loose)\b/i;
const MULT: Record<string, number> = { kg: 1000, g: 1, ml: 1, l: 1000, litre: 1000, litres: 1000, ltr: 1000 };
const KIND: Record<string, string> = { kg: "g", g: "g", ml: "ml", l: "ml", litre: "ml", litres: "ml", ltr: "ml" };

// Pack quantity in the ingredient's product unit (g, ml or each), or null if unknown.
function packQty(p: any, pu: string): number | null {
  const text = `${p.pack_size ?? ""} | ${p.name}`;
  if (pu === "g" || pu === "ml") {
    const multi = text.match(/(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(kg|g|ml|l|litres?|ltr)\b/i);
    if (multi && KIND[multi[3].toLowerCase()] === pu) return +multi[1] * +multi[2] * MULT[multi[3].toLowerCase()];
    let best = 0;
    for (const m of text.matchAll(/(\d+(?:\.\d+)?)\s*(kg|g|ml|l|litres?|ltr)\b/gi)) {
      const u = m[2].toLowerCase();
      if (KIND[u] === pu) best = Math.max(best, +m[1] * MULT[u]);
    }
    if (pu === "ml") { const pt = text.match(/(\d+)\s*pints?/i); if (pt) best = Math.max(best, +pt[1] * 568); }
    if (best) return best;
    const up = pu === "g" ? p.unit_kg : p.unit_l;
    return up ? Math.round((p.price / up) * 1000) : null;
  }
  const ps = String(p.pack_size ?? "");
  let m = ps.match(/^(\d+)\s*(?:each|pk|pack|per pack)\b/i) || p.name.match(/\bx\s?(\d+)\b/i) || p.name.match(/(\d+)\s*(?:pack|pk)\b/i)
    || p.name.match(/(?:^|\s)(\d{1,2})\s+(?![x×%]|g\b|kg|ml|month|pint)[a-z]/i);
  if (m) return +m[1];
  if (/^each$/i.test(ps) || /\b(whole|each)\b/i.test(p.name)) return 1;
  return p.unit_each ? Math.round(p.price / p.unit_each) : null;
}

async function classify() {
  const { data: rules } = await db.from("ing_rules").select("ing,inc,exc,pu,per,pk").not("inc", "is", null);
  const R = new Map((rules ?? []).map((r) => [r.ing, r]));
  const all: any[] = [];
  for (let from = 0; ; from += 1000) {
    const { data } = await db.from("products").select("*").range(from, from + 999);
    all.push(...(data ?? []));
    if (!data || data.length < 1000) break;
  }
  let ok = 0;
  for (const p of all) {
    const r = R.get(p.ing);
    p.qty = null; p.ok = false;
    if (!r) continue;
    const q = packQty(p, r.pu);
    p.qty = q;
    const ratio = q ? (q * Number(r.per)) / Number(r.pk) : 0;
    p.ok = !!q && p.price > 0 && ratio >= 0.2 && ratio <= 8 &&
      new RegExp(r.inc, "i").test(p.name) && !(r.exc && new RegExp(r.exc, "i").test(p.name)) && !GLOBAL_EXC.test(p.name);
    if (p.ok) ok++;
  }
  for (let i = 0; i < all.length; i += 500) {
    const { error } = await db.from("products").upsert(all.slice(i, i + 500), { onConflict: "retailer,rid,ing" });
    if (error) return { error: error.message };
  }
  return { total: all.length, ok };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  const key = req.headers.get("x-admin-key") ?? "";
  const { data } = await db.from("admin_keys").select("key_hash").eq("key_hash", await sha(key)).maybeSingle();
  if (!key || !data) return json({ error: "forbidden" }, 403);
  if (!TOKEN) return json({ error: "APIFY_TOKEN not set" }, 500);
  const b = await req.json().catch(() => ({}));
  try {
    if (b.action === "start") return json(await start(Math.min(b.max ?? 10, 20), b.since ?? "1970-01-01"));
    if (b.action === "poll") return json(await poll());
    if (b.action === "ingest") return json(await ingest(Math.min(b.max ?? 10, 20)));
    if (b.action === "classify") return json(await classify());
    if (b.action === "images") return json(await images(Math.min(b.max ?? 40, 80)));
    return json({ error: "unknown action" }, 400);
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
