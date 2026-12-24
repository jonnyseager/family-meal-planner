-- The invite that works now, whichever adult made it. create_invite stops the last code from working,
-- so the app needs a way to show one already sent without making another.
-- No row when there isn't one: never made, used or expired.
create or replace function public.current_invite() returns table (code text, expires_at timestamptz)
language sql stable security definer set search_path = public as $$
  select i.code, i.expires_at
    from household_invites i
   where i.household_id = my_household() and i.used_at is null and i.expires_at > now()
   order by i.expires_at desc
   limit 1
$$;

revoke all on function public.current_invite() from public, anon;
grant execute on function public.current_invite() to authenticated;
