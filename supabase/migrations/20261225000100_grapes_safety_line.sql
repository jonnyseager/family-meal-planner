-- Whole grapes are a choking risk for young children, and the built-in recipe had no instructions.
-- Built-in rows belong to no household, so this marks nobody's plan as out of date.
update public.recipes
   set method = 'Cut grapes lengthways into quarters for under-fives.'
 where id = 's3' and household_id is null and method = '';
