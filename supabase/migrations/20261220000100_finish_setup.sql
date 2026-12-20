-- Saves a family's setup in one transaction: household settings, members, and the caller's own member link.
-- p_members is a JSON array in display order (keys: name, age, diet, allergies, dislikes, sched, fixed);
-- position is the array index. p_me is the index of the signed-in adult, or null.
-- Table constraints reject bad ages, diets and allergies, which rolls the whole call back.
create or replace function public.finish_setup(
  p_shop text, p_budget numeric, p_together jsonb, p_members jsonb, p_me int
) returns void
language plpgsql security definer set search_path = public as $$
declare h uuid; n int;
begin
  if auth.uid() is null then raise exception 'no_auth'; end if;
  h := my_household();
  if h is null then raise exception 'no_household'; end if;
  perform 1 from households where id = h for update; -- serialise double taps
  if exists (select 1 from members where household_id = h) then raise exception 'already_set_up'; end if;
  if p_members is null or jsonb_typeof(p_members) <> 'array' or jsonb_array_length(p_members) = 0 then
    raise exception 'no_members';
  end if;
  n := jsonb_array_length(p_members);
  if p_me is not null and (p_me < 0 or p_me >= n or p_members -> p_me ->> 'age' is distinct from 'a') then
    raise exception 'bad_me';
  end if;

  update households
     set shop = p_shop, budget = p_budget, together = coalesce(p_together, together)
   where id = h;

  insert into members (household_id, name, age, diet, allergies, dislikes, sched, fixed, position)
  select h, m.v ->> 'name', m.v ->> 'age', coalesce(m.v ->> 'diet', 'all'),
         coalesce(array(select jsonb_array_elements_text(m.v -> 'allergies')), '{}'),
         coalesce(m.v ->> 'dislikes', ''), m.v -> 'sched', m.v -> 'fixed', (m.i - 1)::int
    from jsonb_array_elements(p_members) with ordinality as m(v, i);

  if p_me is not null then
    update household_users
       set member_id = (select id from members where household_id = h and position = p_me)
     where user_id = auth.uid();
  end if;
end $$;

revoke all on function public.finish_setup(text, numeric, jsonb, jsonb, int) from public, anon;
grant execute on function public.finish_setup(text, numeric, jsonb, jsonb, int) to authenticated;
