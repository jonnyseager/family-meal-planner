// POST /functions/v1/plan  { action: generate | set_slot | split | refresh_list, ... }
// Reads the household's data with the caller's token (so row-level security applies), runs the planner,
// then writes the plan with the service role. Apps can only read plans, so every saved slot has passed the allergy check.
import { createClient } from 'jsr:@supabase/supabase-js@2';
import { parseCatalog, type RawCatalog } from '../_shared/planner/catalog.ts';
import { type Body, handle, type PlanData, type StoredPlan } from './handlers.ts';

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
const URL_ = Deno.env.get('SUPABASE_URL')!;
const ANON = Deno.env.get('SUPABASE_ANON_KEY')!;
const SERVICE = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

const toPlan = (row: { week_start: string; slots: unknown; list: unknown; stale: boolean; version: number } | null): StoredPlan | null =>
  row ? { weekStart: row.week_start, slots: row.slots as StoredPlan['slots'], list: row.list as StoredPlan['list'], stale: row.stale, version: row.version } : null;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204 });
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const auth = req.headers.get('Authorization');
  if (!auth) return json({ error: 'no_auth' }, 401);
  let body: Body;
  try { body = await req.json(); } catch { return json({ error: 'bad_json' }, 400); }

  const user = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const { data: hid, error: e0 } = await user.rpc('my_household');
  if (e0) return json({ error: 'no_auth' }, 401);
  if (!hid) return json({ error: 'no_household' }, 404);

  // Read the plan first. Any change to the data below after this point bumps the plan's version (stale trigger),
  // so the version-checked write further down fails with 409 instead of saving a plan built on old allergy data.
  const planQ = await user.from('plans').select('week_start, slots, list, stale, version').maybeSingle();
  if (planQ.error) return json({ error: 'load_failed', detail: planQ.error.message }, 500);

  const [hhQ, memQ, recQ, ingQ, ovQ, pickQ, hidQ, catQ] = await Promise.all([
    user.from('households').select('together, splits, budget, shop').eq('id', hid).single(),
    user.from('members').select('id, name, age, diet, allergies, dislikes, sched, fixed').order('position'),
    user.from('recipes').select('id, name, meal, mins, items, method, xtags'),
    user.from('ingredients').select('id, name, unit, pack, price, aisle, fresh, tags, staple'),
    user.from('ingredient_overrides').select('ingredient_id, pack, price'),
    user.from('product_picks').select('ingredient_id, product_key'),
    user.from('hidden_recipes').select('recipe_id'),
    user.rpc('catalog'),
  ]);
  const failed = [hhQ, memQ, recQ, ingQ, ovQ, pickQ, hidQ].find((q) => q.error);
  if (failed) return json({ error: 'load_failed', detail: failed.error!.message }, 500);

  const hh = hhQ.data!;
  const data: PlanData = {
    hh: { together: hh.together, splits: hh.splits, budget: +hh.budget, shop: hh.shop, hidden: hidQ.data!.map((h) => h.recipe_id) },
    members: memQ.data!.map((m) => ({ ...m, dislikes: m.dislikes ?? '' })),
    recipes: recQ.data!,
    ingredients: ingQ.data!.map((g) => ({ ...g, pack: +g.pack, price: +g.price })),
    overrides: Object.fromEntries(ovQ.data!.map((o) => [o.ingredient_id, { pack: o.pack == null ? null : +o.pack, price: o.price == null ? null : +o.price }])),
    picks: Object.fromEntries(pickQ.data!.map((p) => [p.ingredient_id, p.product_key])),
    catalog: !catQ.error && catQ.data?.items ? parseCatalog(catQ.data as RawCatalog) : null,
    plan: toPlan(planQ.data),
    today: new Date(),
    seed: Date.now() % 1e9,
  };

  const res = handle(data, body);
  if (!res.write) return json(res.body, res.status);

  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { plan, expectedVersion, splits } = res.write;
  const row = { household_id: hid, week_start: plan.weekStart, slots: plan.slots, list: plan.list, stale: plan.stale, version: plan.version, generated_at: new Date().toISOString() };
  const w = expectedVersion === null
    ? await admin.from('plans').upsert(row, { onConflict: 'household_id', ignoreDuplicates: true }).select('version')
    : await admin.from('plans').update(row).eq('household_id', hid).eq('version', expectedVersion).select('version');
  if (w.error) return json({ error: 'write_failed', detail: w.error.message }, 500);
  if (!w.data?.length) {
    const { data: cur } = await user.from('plans').select('week_start, slots, list, stale, version').maybeSingle();
    return json({ error: 'version_conflict', plan: toPlan(cur) }, 409);
  }
  if (body.action === 'generate') {
    // A new plan means a new shopping trip: clear last week's ticks.
    const l = await admin.from('list_state').delete().eq('household_id', hid);
    if (l.error) return json({ error: 'write_failed', detail: l.error.message }, 500);
  }
  if (splits) {
    const s = await admin.from('households').update({ splits }).eq('id', hid);
    if (s.error) return json({ error: 'write_failed', detail: s.error.message }, 500);
  }
  return json(res.body, res.status);
});
