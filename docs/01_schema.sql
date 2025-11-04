
-- 01_schema.sql — Supabase core schema for Smart Pantry & Meal Planner

-- Extensions (if not enabled)
create extension if not exists "pgcrypto";
create extension if not exists "uuid-ossp";

-- Households
create table if not exists households (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists household_members (
  household_id uuid not null references households(id) on delete cascade,
  user_id uuid not null, -- auth.uid()
  role text not null check (role in ('owner','member')) default 'member',
  created_at timestamptz not null default now(),
  primary key (household_id, user_id)
);

-- Catalog of items
create table if not exists items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references households(id) on delete cascade,
  barcode text,
  name text not null,
  brand text,
  size numeric,
  unit text,
  category text,
  shelf_life_days int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Inventory lots (FIFO by expires_on)
create table if not exists inventory (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references households(id) on delete cascade,
  item_id uuid not null references items(id) on delete cascade,
  quantity numeric not null default 0,
  unit text not null,
  location text not null check (location in ('pantry','fridge','freezer')),
  expires_on date,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Recipes & ingredients
create table if not exists recipes (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references households(id) on delete cascade,
  name text not null,
  tags text[],
  steps text,
  source_url text,
  yields numeric default 2,
  image_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists recipe_ingredients (
  id uuid primary key default gen_random_uuid(),
  recipe_id uuid not null references recipes(id) on delete cascade,
  item_id uuid references items(id),
  name text, -- free text fallback
  qty numeric,
  unit text,
  notes text
);

-- Meal plan
create table if not exists meal_plan (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references households(id) on delete cascade,
  week_start date not null,
  day int not null check (day between 1 and 7),
  meal_slot text not null check (meal_slot in ('breakfast','lunch','dinner')),
  recipe_id uuid references recipes(id),
  servings numeric default 2,
  unique (household_id, week_start, day, meal_slot)
);

-- Shopping lists
create table if not exists shopping_lists (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references households(id) on delete cascade,
  week_start date not null,
  store text,
  status text not null check (status in ('open','purchased','archived')) default 'open',
  created_at timestamptz not null default now()
);

create table if not exists shopping_list_items (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references shopping_lists(id) on delete cascade,
  item_id uuid references items(id),
  name text,
  needed_qty numeric,
  unit text,
  matched_inventory_qty numeric default 0,
  status text not null check (status in ('needed','in_cart','purchased','skipped')) default 'needed',
  category text
);

-- Receipts (Phase 2)
create table if not exists receipts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references households(id) on delete cascade,
  image_url text,
  store text,
  purchased_at timestamptz,
  parsed_json jsonb,
  created_at timestamptz not null default now()
);

-- RLS
alter table households enable row level security;
alter table household_members enable row level security;
alter table items enable row level security;
alter table inventory enable row level security;
alter table recipes enable row level security;
alter table recipe_ingredients enable row level security;
alter table meal_plan enable row level security;
alter table shopping_lists enable row level security;
alter table shopping_list_items enable row level security;
alter table receipts enable row level security;

-- Helper function
create or replace function public.is_member(hid uuid) returns boolean as $$
  select exists (
    select 1 from household_members hm
    where hm.household_id = hid and hm.user_id = auth.uid()
  );
$$ language sql stable;

-- Household policies
create policy "households_select" on households for select using (is_member(id));
create policy "households_all" on households for all using (is_member(id)) with check (true);

-- household_members: a user can see/join rows where they are a member
create policy "members_select" on household_members for select using (user_id = auth.uid() or is_member(household_id));
create policy "members_insert" on household_members for insert with check (user_id = auth.uid() or is_member(household_id));
create policy "members_update" on household_members for update using (user_id = auth.uid() or is_member(household_id)) with check (user_id = auth.uid() or is_member(household_id));
create policy "members_delete" on household_members for delete using (user_id = auth.uid() or is_member(household_id));

-- Template policy generator for tables with household_id
do $$
declare t text;
begin
  foreach t in array array['items','inventory','recipes','meal_plan','shopping_lists','shopping_list_items','receipts'] loop
    execute format('
      create policy "select_%1$s" on %1$s for select using (is_member(household_id));
      create policy "insert_%1$s" on %1$s for insert with check (is_member(household_id));
      create policy "update_%1$s" on %1$s for update using (is_member(household_id)) with check (is_member(household_id));
      create policy "delete_%1$s" on %1$s for delete using (is_member(household_id));
    ', t);
  end loop;
end$$;
