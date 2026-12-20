-- finish_setup: atomic family setup. Run on the branch with execute_sql.
-- Rolls back everything it creates. Any failed check raises an error.
begin;
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid(); d uuid := gen_random_uuid();
  e uuid := gen_random_uuid(); f uuid := gen_random_uuid();
  ha uuid; hc uuid; hd uuid; he uuid; hf uuid; ma uuid; msg text; n int;
  sched jsonb := '{"breakfast":[true,true,true,true,true,true,true],"lunch":[true,true,true,true,true,true,true],"dinner":[true,true,true,true,true,true,true],"snacks":[1,1,1,1,1,1,1]}';
  fixed jsonb := '{"breakfast":"","lunch":"","dinner":"","snack":""}';
  tog jsonb := '{"breakfast":false,"lunch":false,"dinner":true}';
  fam jsonb; bad jsonb;
begin
  insert into auth.users (id, email, aud, role)
  select u, u || '@test.local', 'authenticated', 'authenticated' from unnest(array[a, b, c, d, e, f]) u;

  fam := jsonb_build_array(
    jsonb_build_object('name','Sam','age','a','diet','all','allergies','[]'::jsonb,'dislikes','','sched',sched,'fixed',fixed),
    jsonb_build_object('name','Alex','age','a','diet','veg','allergies','[]'::jsonb,'dislikes','mushrooms','sched',sched,'fixed',fixed),
    jsonb_build_object('name','Kit','age','c','diet','all','allergies','["nuts"]'::jsonb,'dislikes','','sched',sched,'fixed',fixed));

  -- Happy path: A
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  set local role authenticated;
  ha := create_household('A family');
  perform finish_setup('Aldi', 65, tog, fam, 0);
  reset role;
  assert (select count(*) from members where household_id = ha) = 3, 'three members written';
  assert (select array_agg(position order by position) from members where household_id = ha) = array[0,1,2], 'positions 0,1,2';
  assert (select name from members where household_id = ha and position = 2) = 'Kit', 'display order kept';
  assert (select allergies from members where household_id = ha and position = 2) = array['nuts'], 'child allergy saved';
  assert (select diet from members where household_id = ha and position = 1) = 'veg', 'diet saved';
  assert (select shop from households where id = ha) = 'Aldi', 'shop saved';
  assert (select budget from households where id = ha) = 65, 'budget saved';
  assert (select together from households where id = ha) = tog, 'together saved';
  assert (select m.position from household_users hu join members m on m.id = hu.member_id where hu.user_id = a) = 0,
    'A member_id is member 0';

  -- Second call: already_set_up
  set local role authenticated;
  begin perform finish_setup('Aldi', 65, tog, fam, 0); msg := null; exception when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'already_set_up', 'second call should be already_set_up, got ' || coalesce(msg, 'no error');
  assert (select count(*) from members where household_id = ha) = 3, 'second call wrote nothing';

  -- B has no household
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin perform finish_setup('Aldi', 65, tog, fam, 0); msg := null; exception when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'no_household', 'no household should be no_household, got ' || coalesce(msg, 'no error');

  -- C: p_me points at the child -> bad_me, nothing written
  perform set_config('request.jwt.claims', json_build_object('sub', c, 'role', 'authenticated')::text, true);
  set local role authenticated;
  hc := create_household('C family');
  begin perform finish_setup('Aldi', 65, tog, fam, 2); msg := null; exception when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'bad_me', 'child as me should be bad_me, got ' || coalesce(msg, 'no error');
  assert (select count(*) from members where household_id = hc) = 0, 'bad_me wrote no members';
  assert (select shop from households where id = hc) is null, 'bad_me left household untouched';
  -- out of range too
  set local role authenticated;
  begin perform finish_setup('Aldi', 65, tog, fam, 3); msg := null; exception when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'bad_me', 'out of range should be bad_me, got ' || coalesce(msg, 'no error');

  -- C: empty list -> no_members
  set local role authenticated;
  begin perform finish_setup('Aldi', 65, tog, '[]'::jsonb, 0); msg := null; exception when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'no_members', 'empty list should be no_members, got ' || coalesce(msg, 'no error');

  -- C: allergy not in the list -> check_violation, nothing written
  bad := fam || jsonb_build_array(
    jsonb_build_object('name','Pat','age','c','diet','all','allergies','["peanut"]'::jsonb,'dislikes','','sched',sched,'fixed',fixed));
  set local role authenticated;
  begin perform finish_setup('Aldi', 65, tog, bad, 0); msg := null; n := null;
  exception when check_violation then msg := 'check_violation'; when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'check_violation', 'peanut should be check_violation, got ' || coalesce(msg, 'no error');
  assert (select count(*) from members where household_id = hc) = 0, 'check failure wrote no members';
  assert (select shop from households where id = hc) is null, 'check failure left household untouched';
  assert (select member_id from household_users where user_id = c) is null, 'check failure left member_id null';

  -- C can still finish after all those failures
  set local role authenticated;
  perform finish_setup('Lidl', 80, tog, fam, 1);
  reset role;
  assert (select count(*) from members where household_id = hc) = 3, 'C finishes after failed tries';
  assert (select m.name from household_users hu join members m on m.id = hu.member_id where hu.user_id = c) = 'Alex',
    'C member_id is member 1';

  -- p_me null: members written, member_id stays null
  perform set_config('request.jwt.claims', json_build_object('sub', d, 'role', 'authenticated')::text, true);
  set local role authenticated;
  hd := create_household('D family');
  perform finish_setup('Tesco', 70, tog, fam, null);
  reset role;
  assert (select count(*) from members where household_id = hd) = 3, 'null me: members written';
  assert (select member_id from household_users where user_id = d) is null, 'null me: member_id stays null';

  -- Anonymous role cannot call it
  set local role anon;
  begin perform finish_setup('Aldi', 65, tog, fam, 0); msg := null; exception when insufficient_privilege then msg := 'denied'; when others then msg := sqlerrm; end;
  reset role;
  assert msg = 'denied', 'anon must be denied, got ' || coalesce(msg, 'no error');
end $$;
rollback;
