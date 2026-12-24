-- Row-level security and household membership. Run on the branch with execute_sql.
-- Rolls back everything it creates. Any failed check raises an error.
begin;
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
  ha uuid; hc uuid; am uuid; code text; code2 text; n int; ok bool;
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
  insert into members (household_id, name, age, sched, fixed) values (ha, 'Sam', 'a', sched, fixed) returning id into am;
  code := create_invite();
  assert code ~ '^[A-HJ-NP-Z2-9]{6}$', 'invite code format';
  -- A reads its invite back, as often as it likes
  assert (select inv.code from current_invite() inv) = code, 'A reads back the invite it made';
  assert (select inv.expires_at from current_invite() inv) > now(), 'the invite has its date';
  assert (select inv.code from current_invite() inv) = code, 'reading an invite again gives the same code';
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
  assert (select count(*) from household_invites where household_id = ha and used_at is null) = 1, 'reading an invite makes no other';

  -- C has its own household and sees nothing of A's
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  hc := create_household('C family');
  assert (select count(*) from members) = 0, 'C must not see A members';
  assert (select count(*) from households) = 1, 'C sees only its own household';
  assert not exists (select 1 from current_invite()), 'C must not see the invite to A household';
  begin insert into members (household_id, name, age, sched, fixed) values (ha, 'Intruder', 'a', sched, fixed); ok := false;
  exception when others then ok := true; end;
  assert ok, 'C must not write into A household';
  -- C can't link itself to one of A's members
  begin update household_users set member_id = am where user_id = c; ok := false; exception when others then ok := true; end;
  assert ok, 'cross-household member link refused';
  update households set budget = 999 where id = ha;
  -- C joining A while already in a household
  begin perform join_household(code); ok := false; exception when others then ok := sqlerrm = 'already_in_household'; end;
  assert ok, 'C join while in household -> already_in_household';
  reset role;
  assert (select budget from households where id = ha) = 70, 'C update of A household must not apply';

  -- B: bad code, then good code, then the used code again
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  assert join_household('ZZZZZZ') is null, 'unknown code -> null';
  assert join_household(code) = ha, 'B joins A household';
  assert (select count(*) from members) = 1, 'B sees A member';
  assert not exists (select 1 from current_invite()), 'a used invite is not shown';
  reset role;

  -- used code, as a fresh user D... reuse C after leaving
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform leave_household();
  assert join_household(code) is null, 'used code -> null';
  reset role;
  assert not exists (select 1 from households where id = hc), 'C household deleted when its last adult left';

  -- expired code
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  code2 := create_invite();
  -- apps can't write splits directly (only the plan function can)
  begin update households set splits = '{"x":true}' where id = ha; ok := false; exception when others then ok := true; end;
  assert ok, 'direct splits write refused';
  reset role;
  assert (select count(*) from household_invites where household_id = ha and used_at is null) = 1, 'one live invite per household';
  -- B is shown the one A made, until it expires
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  assert (select inv.code from current_invite() inv) = code2, 'B reads the invite A made';
  reset role;
  update household_invites set expires_at = now() - interval '1 minute' where household_invites.code = code2;
  set local role authenticated;
  assert not exists (select 1 from current_invite()), 'an expired invite is not shown';
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  assert join_household(code2) is null, 'expired code -> null';
  -- after 10 wrong codes in an hour the account is locked out of joining
  for n in 1..8 loop perform join_household('ZZZZZZ'); end loop;
  begin perform join_household('ZZZZZZ'); ok := false; exception when others then ok := sqlerrm = 'too_many_attempts'; end;
  assert ok, 'brute force -> too_many_attempts';
  -- a user can't link themselves to another household's member, and can't write splits directly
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

  -- unknown allergen tags are refused (as the owner role, so only the tag check can fail)
  begin insert into ingredients (id, household_id, name, unit, pack, price, aisle, tags) values ('zz_bad', null, 'x', '', 1, 1, 0, '{peanut}'); ok := false;
  exception when others then ok := true; end;
  assert ok, 'unknown tag refused';
  -- the concept web build's catalog() still works
  assert jsonb_typeof(catalog()) = 'object' and catalog() ? 'items' and catalog() ? 'rules', 'catalog() shape';
  raise notice 'rls_test: all checks passed';
end $$;
rollback;
