-- Plans go stale when anything the planner reads changes. Run on the branch with execute_sql.
-- Rolls back everything it creates. Any failed check raises an error.
begin;
do $$
declare
  h uuid; m uuid; v int;
  sched jsonb := '{"breakfast":[true,true,true,true,true,true,true],"lunch":[true,true,true,true,true,true,true],"dinner":[true,true,true,true,true,true,true],"snacks":[1,1,1,1,1,1,1]}';
  fixed jsonb := '{"breakfast":"","lunch":"","dinner":"","snack":""}';
  procedure_reset text := 'update public.plans set stale = false where household_id = $1';
begin
  insert into public.households (name) values ('Stale test') returning id into h;
  insert into public.members (household_id, name, age, sched, fixed) values (h, 'Kid', 'c', sched, fixed) returning id into m;
  insert into public.plans (household_id, week_start, slots, list) values (h, current_date, '[]', '{}');

  -- list ticks never mark the plan stale
  insert into public.list_state (household_id, ingredient_id, ticked) values (h, 'mlk', true);
  update public.list_state set have = true where household_id = h;
  assert not (select stale from public.plans where household_id = h), 'list_state marked plan stale';

  -- splits are written by the plan function itself, so they must not mark it stale
  update public.households set splits = '{"0-dinner-x":true}' where id = h;
  assert not (select stale from public.plans where household_id = h), 'splits marked plan stale';

  update public.members set allergies = '{nuts}' where id = m;
  assert (select stale from public.plans where household_id = h), 'member update';
  execute procedure_reset using h;

  insert into public.members (household_id, name, age, sched, fixed) values (h, 'Adult', 'a', sched, fixed);
  assert (select stale from public.plans where household_id = h), 'member insert';
  execute procedure_reset using h;

  delete from public.members where id = m;
  assert (select stale from public.plans where household_id = h), 'member delete';
  execute procedure_reset using h;

  update public.households set budget = 90 where id = h;
  assert (select stale from public.plans where household_id = h), 'budget';
  execute procedure_reset using h;

  update public.households set together = '{"breakfast":true,"lunch":false,"dinner":true}' where id = h;
  assert (select stale from public.plans where household_id = h), 'together';
  execute procedure_reset using h;

  update public.households set shop = 'Aldi' where id = h;
  assert (select stale from public.plans where household_id = h), 'shop';
  execute procedure_reset using h;

  update public.households set name = 'Renamed' where id = h;
  assert not (select stale from public.plans where household_id = h), 'rename marked plan stale';

  insert into public.hidden_recipes (household_id, recipe_id) values (h, 'd1');
  assert (select stale from public.plans where household_id = h), 'hidden insert';
  execute procedure_reset using h;

  delete from public.hidden_recipes where household_id = h;
  assert (select stale from public.plans where household_id = h), 'hidden delete';
  execute procedure_reset using h;

  insert into public.recipes (id, household_id, name, meal, mins, items, method, xtags)
    values ('stale-test-r', h, 'Toast', 'snack', 5, '[["brd",1]]', '', '{}');
  assert (select stale from public.plans where household_id = h), 'own recipe insert';
  execute procedure_reset using h;

  insert into public.ingredients (id, household_id, name, unit, pack, price, aisle) values ('stale-test-pesto', h, 'Pesto', 'g', 190, 2, 4);
  execute procedure_reset using h;
  update public.ingredients set tags = '{nuts}' where id = 'stale-test-pesto';
  assert (select stale from public.plans where household_id = h), 'own ingredient tag change';
  execute procedure_reset using h;

  -- a data change also bumps the version, so a plan write that started earlier gets a 409
  v := (select version from public.plans where household_id = h);
  update public.members set dislikes = 'olives' where household_id = h;
  assert (select version from public.plans where household_id = h) = v + 1, 'version bumped on data change';
  execute procedure_reset using h;

  insert into public.ingredient_overrides (household_id, ingredient_id, price) values (h, 'mlk', 2);
  assert (select stale from public.plans where household_id = h), 'override insert';
  execute procedure_reset using h;

  -- the plans and list_state tables are published for realtime
  assert (select count(*) from pg_publication_tables
          where pubname = 'supabase_realtime' and schemaname = 'public' and tablename in ('plans','list_state')) = 2,
    'realtime publication';
end $$;
rollback;
