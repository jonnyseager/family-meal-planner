-- Fixes from the whole-branch review of the backend.

-- 1. A data change must invalidate a plan write that started before it. Bump the version as well as the
--    stale flag, so the plan function's version-checked write fails with 409 instead of saving stale=false.
create or replace function public.mark_plan_stale() returns trigger
language plpgsql security definer set search_path = public as $$
declare h uuid;
begin
  h := case when tg_op = 'DELETE' then old.household_id else new.household_id end;
  if h is not null then
    update public.plans set stale = true, version = version + 1 where household_id = h;
  end if;
  return null;
end $$;

create or replace function public.mark_plan_stale_household() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.plans set stale = true, version = version + 1 where household_id = new.id;
  return null;
end $$;

-- 2. Editing a household's own ingredient (e.g. adding a "nuts" tag) changes what is safe.
create trigger ingredients_stale after insert or update or delete on public.ingredients
  for each row execute function public.mark_plan_stale(); -- global rows have no household and are skipped

-- 3. Only known tags, so a typo like "Nuts" or "peanut" can't make an ingredient look allergen-free.
alter table public.ingredients add constraint ingredients_tags_known
  check (tags <@ array['meat','fish','gluten','dairy','egg','nuts','sesame','soy']::text[]);
alter table public.recipes add constraint recipes_xtags_known
  check (xtags <@ array['meat','fish','gluten','dairy','egg','nuts','sesame','soy']::text[]);

-- 4. Invite codes: strong randomness, one live code per household, revoked when anyone leaves,
--    and at most 10 wrong codes per account per hour. A wrong, used or expired code all look the same.
create table public.join_attempts (
  user_id uuid not null references auth.users on delete cascade,
  at timestamptz not null default now()
);
create index on public.join_attempts (user_id, at);
alter table public.join_attempts enable row level security; -- no policies: only the functions below touch it
grant all on public.join_attempts to service_role;

create or replace function public.create_invite() returns text
language plpgsql security definer set search_path = public as $$
declare h uuid := my_household(); c text; b bytea; alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  if h is null then raise exception 'no_household'; end if;
  delete from household_invites where household_id = h and used_at is null;
  loop
    b := extensions.gen_random_bytes(6);
    select string_agg(substr(alphabet, 1 + (get_byte(b, i) % 32), 1), '' order by i) into c from generate_series(0, 5) i;
    exit when not exists (select 1 from household_invites where code = c);
  end loop;
  insert into household_invites (code, household_id, created_by) values (c, h, auth.uid());
  return c;
end $$;

-- Returns the household id, or null when the code doesn't work (unknown, used or expired).
create or replace function public.join_household(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare inv household_invites%rowtype;
begin
  if auth.uid() is null then raise exception 'no_auth'; end if;
  if exists (select 1 from household_users where user_id = auth.uid()) then raise exception 'already_in_household'; end if;
  if (select count(*) from join_attempts where user_id = auth.uid() and at > now() - interval '1 hour') >= 10 then
    raise exception 'too_many_attempts';
  end if;
  select * into inv from household_invites where code = upper(trim(p_code)) for update;
  if not found or inv.used_at is not null or inv.expires_at < now() then
    insert into join_attempts (user_id) values (auth.uid());
    return null;
  end if;
  insert into household_users (household_id, user_id) values (inv.household_id, auth.uid());
  update household_invites set used_by = auth.uid(), used_at = now() where code = inv.code;
  return inv.household_id;
end $$;

create or replace function public.leave_household() returns void
language plpgsql security definer set search_path = public as $$
declare h uuid := my_household();
begin
  delete from household_invites where household_id = h and used_at is null;
  delete from household_users where user_id = auth.uid();
end $$;

revoke all on function public.create_invite(), public.join_household(text), public.leave_household() from public, anon;
grant execute on function public.create_invite(), public.join_household(text), public.leave_household() to authenticated;

-- 9. Apps may change only these household settings. Splits are written by the plan function.
revoke update on public.households from authenticated;
grant update (name, shop, budget, together) on public.households to authenticated;

-- 11. A user can only link themselves to a member of their own household.
drop policy household_users_link_member on public.household_users;
create policy household_users_link_member on public.household_users for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid() and household_id = my_household()
    and (member_id is null or exists (select 1 from public.members m where m.id = member_id and m.household_id = my_household())));

-- 13. Deleting an account clears its id from invites and shopping ticks.
alter table public.household_invites
  add constraint household_invites_created_by_fkey foreign key (created_by) references auth.users on delete set null,
  add constraint household_invites_used_by_fkey foreign key (used_by) references auth.users on delete set null;
alter table public.list_state
  add constraint list_state_updated_by_fkey foreign key (updated_by) references auth.users on delete set null;
