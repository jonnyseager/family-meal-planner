// POST /functions/v1/delete-account
// Deletes the caller's account (App Store guideline 5.1.1(v)). Leaves the household first, as the user,
// so the household and all its data are removed when the last adult goes. Then deletes the auth user.
import { createClient } from 'jsr:@supabase/supabase-js@2';

const json = (body: unknown, status: number) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const auth = req.headers.get('Authorization');
  if (!auth) return json({ error: 'no_auth' }, 401);

  const user = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: auth } }, auth: { persistSession: false },
  });
  const { data: u, error: ue } = await user.auth.getUser(auth.replace(/^Bearer\s+/i, ''));
  if (ue || !u?.user) return json({ error: 'no_auth' }, 401);

  const { error: le } = await user.rpc('leave_household');
  if (le) return json({ error: 'leave_failed', detail: le.message }, 500);

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
  const { error: de } = await admin.auth.admin.deleteUser(u.user.id);
  if (de) return json({ error: 'delete_failed', detail: de.message }, 500);
  return new Response(null, { status: 204 });
});
