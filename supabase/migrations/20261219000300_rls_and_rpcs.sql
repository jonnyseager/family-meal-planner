-- Household membership functions and row-level security.

create or replace function public.my_household() returns uuid
language sql stable security definer set search_path = public as $$
  select household_id from household_users where user_id = auth.uid()
$$;

create or replace function public.create_household(p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare h uuid;
begin
  if auth.uid() is null then raise exception 'no_auth'; end if;
  if exists (select 1 from household_users where user_id = auth.uid()) then raise exception 'already_in_household'; end if;
  insert into households (name) values (coalesce(nullif(trim(p_name), ''), 'Our family')) returning id into h;
  insert into household_users (household_id, user_id) values (h, auth.uid());
  return h;
end $$;

create or replace function public.create_invite() returns text
language plpgsql security definer set search_path = public as $$
declare h uuid := my_household(); c text; alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  if h is null then raise exception 'no_household'; end if;
  loop
    select string_agg(substr(alphabet, 1 + floor(random() * 32)::int, 1), '') into c from generate_series(1, 6);
    exit when not exists (select 1 from household_invites where code = c);
  end loop;
  insert into household_invites (code, household_id, created_by) values (c, h, auth.uid());
  return c;
end $$;

create or replace function public.join_household(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare inv household_invites%rowtype;
begin
  if auth.uid() is null then raise exception 'no_auth'; end if;
  select * into inv from household_invites where code = upper(trim(p_code)) for update;
  if not found then raise exception 'invite_not_found'; end if;
  if inv.used_at is not null then raise exception 'invite_used'; end if;
  if inv.expires_at < now() then raise exception 'invite_expired'; end if;
  if exists (select 1 from household_users where user_id = auth.uid()) then raise exception 'already_in_household'; end if;
  insert into household_users (household_id, user_id) values (inv.household_id, auth.uid());
  update household_invites set used_by = auth.uid(), used_at = now() where code = inv.code;
  return inv.household_id;
end $$;

create or replace function public.leave_household() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from household_users where user_id = auth.uid();
end $$;

-- When the last adult leaves (or their account is deleted), the household and all its data go.
create or replace function public.drop_empty_household() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from household_users where household_id = old.household_id) then
    delete from households where id = old.household_id;
  end if;
  return null;
end $$;
create trigger household_users_drop_empty after delete on public.household_users
  for each row execute function public.drop_empty_household();

revoke all on function public.my_household(), public.create_household(text), public.create_invite(),
  public.join_household(text), public.leave_household(), public.drop_empty_household() from public, anon;
grant execute on function public.my_household(), public.create_household(text), public.create_invite(),
  public.join_household(text), public.leave_household() to authenticated;

-- Policies
create policy households_read on public.households for select to authenticated using (id = my_household());
create policy households_update on public.households for update to authenticated
  using (id = my_household()) with check (id = my_household());

create policy household_users_read on public.household_users for select to authenticated using (household_id = my_household());
create policy household_users_link_member on public.household_users for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and household_id = my_household());

-- household_invites: no policies; reachable only through the functions above.

create policy ingredients_read on public.ingredients for select to authenticated
  using (household_id is null or household_id = my_household());
create policy ingredients_write on public.ingredients for insert to authenticated with check (household_id = my_household());
create policy ingredients_update on public.ingredients for update to authenticated
  using (household_id = my_household()) with check (household_id = my_household());
create policy ingredients_delete on public.ingredients for delete to authenticated using (household_id = my_household());

create policy recipes_read on public.recipes for select to authenticated
  using (household_id is null or household_id = my_household());
create policy recipes_write on public.recipes for insert to authenticated with check (household_id = my_household());
create policy recipes_update on public.recipes for update to authenticated
  using (household_id = my_household()) with check (household_id = my_household());
create policy recipes_delete on public.recipes for delete to authenticated using (household_id = my_household());

create policy members_all on public.members for all to authenticated
  using (household_id = my_household()) with check (household_id = my_household());
create policy overrides_all on public.ingredient_overrides for all to authenticated
  using (household_id = my_household()) with check (household_id = my_household());
create policy hidden_all on public.hidden_recipes for all to authenticated
  using (household_id = my_household()) with check (household_id = my_household());
create policy picks_all on public.product_picks for all to authenticated
  using (household_id = my_household()) with check (household_id = my_household());
create policy list_state_all on public.list_state for all to authenticated
  using (household_id = my_household()) with check (household_id = my_household());

-- Plans are read-only to apps: only the plan function (service role) writes them,
-- so a slot can never be set to a recipe that skipped the allergy check.
create policy plans_read on public.plans for select to authenticated using (household_id = my_household());

-- Table privileges (this project does not grant new tables to API roles automatically). RLS above still applies.
grant select, update on public.households to authenticated;
grant select on public.household_users to authenticated;
grant update (member_id) on public.household_users to authenticated;
grant select, insert, update, delete on public.members, public.ingredients, public.ingredient_overrides,
  public.recipes, public.hidden_recipes, public.product_picks, public.list_state to authenticated;
grant select on public.plans to authenticated;
grant all on public.households, public.household_users, public.household_invites, public.members, public.ingredients,
  public.ingredient_overrides, public.recipes, public.hidden_recipes, public.product_picks, public.plans, public.list_state
  to service_role;
