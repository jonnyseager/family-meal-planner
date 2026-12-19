-- Mark a household's plan stale when anything the planner reads changes, so every device can offer "Refresh plan".
-- List ticks (list_state) and splits (written by the plan function itself) deliberately do not count.

create or replace function public.mark_plan_stale() returns trigger
language plpgsql security definer set search_path = public as $$
declare h uuid;
begin
  h := case when tg_op = 'DELETE' then old.household_id else new.household_id end;
  if h is not null then
    update public.plans set stale = true where household_id = h and not stale;
  end if;
  return null;
end $$;

create or replace function public.mark_plan_stale_household() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.plans set stale = true where household_id = new.id and not stale;
  return null;
end $$;

revoke execute on function public.mark_plan_stale() from public, anon, authenticated;
revoke execute on function public.mark_plan_stale_household() from public, anon, authenticated;

create trigger members_stale after insert or update or delete on public.members
  for each row execute function public.mark_plan_stale();
create trigger hidden_recipes_stale after insert or update or delete on public.hidden_recipes
  for each row execute function public.mark_plan_stale();
create trigger recipes_stale after insert or update or delete on public.recipes
  for each row execute function public.mark_plan_stale(); -- built-in rows have no household, so they are skipped
create trigger ingredient_overrides_stale after insert or update or delete on public.ingredient_overrides
  for each row execute function public.mark_plan_stale();
create trigger households_stale after update of together, budget, shop on public.households
  for each row when (old.together is distinct from new.together or old.budget is distinct from new.budget or old.shop is distinct from new.shop)
  execute function public.mark_plan_stale_household();

-- Live updates for the whole family
alter publication supabase_realtime add table public.plans, public.list_state;
