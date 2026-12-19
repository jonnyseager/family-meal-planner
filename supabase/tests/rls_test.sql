-- Row-level security and household membership. Run on the branch with execute_sql.
-- Rolls back everything it creates. Any failed check raises an error.
begin;
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
  ha uuid; hc uuid; code text; code2 text; n int; ok bool;
  sched jsonb := '{"breakfast":[true,true,true,true,true,true,true],"lunch":[true,true,true,true,true,true,true],"dinner":[true,true,true,true,true,true,true],"snacks":[1,1,1,1,1,1,1]}';
  fixed jsonb := '{"breakfast":"","lunch":"","dinner":"","snack":""}';
begin
  insert into auth.users (id, email, aud, role) values
    (a, a || '@test.local', 'authenticated', 'authenticated'),
    (b, b || '@test.local', 'authenticated', 'authenticated'),
    (c, c || '@test.local', 'authenticated', 'authenticated');

  -- A creates a household and adds a member
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  ha := create_household('A family');
  assert ha is not null and my_household() = ha, 'A should own a household';
  insert into members (household_id, name, age, sched, fixed) values (ha, 'Sam', 'a', sched, fixed);
  code := create_invite();
  assert code ~ '^[A-HJ-NP-Z2-9]{6}$', 'invite code format';
  -- A cannot create a second household
  begin perform create_household('again'); ok := false; exception when others then ok := sqlerrm = 'already_in_household'; end;
  assert ok, 'second household should fail with already_in_household';
  -- nobody writes global ingredients
  begin insert into ingredients (id, household_id, name, unit, pack, price, aisle) values ('zz_global', null, 'x', '', 1, 1, 0); ok := false;
  exception when others then ok := true; end;
  assert ok, 'global ingredient insert should be refused';
  -- global recipes are readable
  assert (select count(*) from recipes where household_id is null) = 44, 'built-in recipes readable';
  reset role;

  -- C has its own household and sees nothing of A's
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  hc := create_household('C family');
  assert (select count(*) from members) = 0, 'C must not see A members';
  assert (select count(*) from households) = 1, 'C sees only its own household';
  begin insert into members (household_id, name, age, sched, fixed) values (ha, 'Intruder', 'a', sched, fixed); ok := false;
  exception when others then ok := true; end;
  assert ok, 'C must not write into A household';
  update households set budget = 999 where id = ha;
  -- C joining A while already in a household
  begin perform join_household(code); ok := false; exception when others then ok := sqlerrm = 'already_in_household'; end;
  assert ok, 'C join while in household -> already_in_household';
  reset role;
  assert (select budget from households where id = ha) = 70, 'C update of A household must not apply';

  -- B: bad code, then good code, then the used code again
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin perform join_household('ZZZZZZ'); ok := false; exception when others then ok := sqlerrm = 'invite_not_found'; end;
  assert ok, 'unknown code -> invite_not_found';
  assert join_household(code) = ha, 'B joins A household';
  assert (select count(*) from members) = 1, 'B sees A member';
  reset role;

  -- used code, as a fresh user D... reuse C after leaving
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform leave_household();
  begin perform join_household(code); ok := false; exception when others then ok := sqlerrm = 'invite_used'; end;
  assert ok, 'used code -> invite_used';
  reset role;
  assert not exists (select 1 from households where id = hc), 'C household deleted when its last adult left';

  -- expired code
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  code2 := create_invite();
  reset role;
  update household_invites set expires_at = now() - interval '1 minute' where household_invites.code = code2;
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin perform join_household(code2); ok := false; exception when others then ok := sqlerrm = 'invite_expired'; end;
  assert ok, 'expired code -> invite_expired';
  -- invites are not readable directly (no grant, no policy)
  begin perform count(*) from household_invites; ok := false; exception when others then ok := true; end;
  assert ok, 'invites hidden from direct reads';
  reset role;

  -- A and B leave: household and its members go
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated; perform leave_household(); reset role;
  assert exists (select 1 from households where id = ha), 'household stays while B remains';
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated; perform leave_household(); reset role;
  assert not exists (select 1 from households where id = ha), 'household deleted after last adult leaves';
  assert not exists (select 1 from members where household_id = ha), 'members deleted with household';

  -- the concept web build's catalog() still works
  assert jsonb_typeof(catalog()) = 'object' and catalog() ? 'items' and catalog() ? 'rules', 'catalog() shape';
  raise notice 'rls_test: all checks passed';
end $$;
rollback;
