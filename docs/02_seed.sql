
-- 02_seed.sql — Seed household, members, items, sample recipes

-- Substitute the following with your auth user id
-- select auth.uid();
-- For local testing, set with: select set_config('request.jwt.claim.sub', '<YOUR-UUID>', false);

-- 1) Create household
insert into households (name) values ('My Household') returning id;

-- Assume we captured it as :hid in your SQL runner.
-- 2) Join current user as owner
-- insert into household_members(household_id, user_id, role) values (:hid, auth.uid(), 'owner');

-- 3) Common items (subset)
insert into items (household_id, name, unit, category, shelf_life_days)
values
  (:hid, 'Milk', 'L', 'Dairy', 7),
  (:hid, 'Eggs', 'piece', 'Dairy', 21),
  (:hid, 'Chicken Breast', 'g', 'Meat', 2),
  (:hid, 'Spinach', 'g', 'Produce', 5),
  (:hid, 'Olive Oil', 'ml', 'Pantry', 365),
  (:hid, 'Garlic', 'g', 'Produce', 30),
  (:hid, 'Onion', 'g', 'Produce', 20),
  (:hid, 'Rice', 'g', 'Pantry', 365);

-- 4) Example recipe
-- Get item ids for recipe_ingredients mapping or use free-text 'name'
-- Here we use free-text to avoid dependency on item IDs
insert into recipes (household_id, name, tags, steps, yields)
values (:hid, 'Garlic Chicken & Spinach', '{"easy","dinner"}', '1) Season chicken. 2) Sear. 3) Add garlic & spinach. 4) Serve.', 2);

-- Find recipe id (e.g., select id from recipes where name = 'Garlic Chicken & Spinach' and household_id=:hid limit 1)
-- Then add ingredients (free-text names)
-- insert into recipe_ingredients (recipe_id, name, qty, unit) values
--   (:rid, 'Chicken Breast', 400, 'g'),
--   (:rid, 'Garlic', 10, 'g'),
--   (:rid, 'Spinach', 150, 'g'),
--   (:rid, 'Olive Oil', 15, 'ml');
