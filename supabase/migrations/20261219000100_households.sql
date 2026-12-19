-- Shared households for the native app. RLS is enabled on every table here; policies come in 20261219000300.

create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  shop text,
  budget numeric not null default 70 check (budget >= 10),
  together jsonb not null default '{"breakfast":false,"lunch":false,"dinner":true}',
  splits jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create table public.members (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households on delete cascade,
  name text not null,
  age text not null check (age in ('t','y','c','o','a')),
  diet text not null default 'all' check (diet in ('all','veg')),
  allergies text[] not null default '{}'
    check (allergies <@ array['gluten','dairy','egg','fish','nuts','sesame','soy']::text[]),
  dislikes text not null default '',
  sched jsonb not null,
  fixed jsonb not null,
  position int not null default 0
);
create index on public.members (household_id);

create table public.household_users (
  household_id uuid not null references public.households on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  member_id uuid references public.members on delete set null,
  joined_at timestamptz not null default now(),
  primary key (household_id, user_id),
  unique (user_id)
);

create table public.household_invites (
  code text primary key check (code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  household_id uuid not null references public.households on delete cascade,
  created_by uuid,
  expires_at timestamptz not null default now() + interval '7 days',
  used_by uuid,
  used_at timestamptz
);

create table public.ingredients (
  id text primary key,
  household_id uuid references public.households on delete cascade, -- null = global
  name text not null,
  unit text not null check (unit in ('','g','ml')),
  pack numeric not null check (pack > 0),
  price numeric not null check (price >= 0),
  aisle smallint not null check (aisle between 0 and 5),
  fresh bool not null default false,
  tags text[] not null default '{}',
  staple bool not null default false
);
create index on public.ingredients (household_id);

create table public.ingredient_overrides (
  household_id uuid not null references public.households on delete cascade,
  ingredient_id text not null references public.ingredients on delete cascade,
  pack numeric check (pack > 0),
  price numeric check (price >= 0),
  primary key (household_id, ingredient_id)
);

create table public.recipes (
  id text primary key,
  household_id uuid references public.households on delete cascade, -- null = built-in
  name text not null,
  meal text not null check (meal in ('breakfast','lunch','dinner','snack')),
  mins int not null default 0,
  items jsonb not null,
  method text not null default '',
  xtags text[] not null default '{}',
  image_path text,
  source_url text
);
create index on public.recipes (household_id);

create table public.hidden_recipes (
  household_id uuid not null references public.households on delete cascade,
  recipe_id text not null references public.recipes on delete cascade,
  primary key (household_id, recipe_id)
);

create table public.product_picks (
  household_id uuid not null references public.households on delete cascade,
  ingredient_id text not null,
  product_key text not null,
  primary key (household_id, ingredient_id)
);

create table public.plans (
  household_id uuid primary key references public.households on delete cascade,
  week_start date not null,
  slots jsonb not null,
  list jsonb not null,
  stale bool not null default false,
  version int not null default 1,
  generated_at timestamptz not null default now()
);

create table public.list_state (
  household_id uuid not null references public.households on delete cascade,
  ingredient_id text not null,
  ticked bool not null default false,
  have bool not null default false,
  updated_by uuid,
  updated_at timestamptz not null default now(),
  primary key (household_id, ingredient_id)
);

alter table public.households enable row level security;
alter table public.members enable row level security;
alter table public.household_users enable row level security;
alter table public.household_invites enable row level security;
alter table public.ingredients enable row level security;
alter table public.ingredient_overrides enable row level security;
alter table public.recipes enable row level security;
alter table public.hidden_recipes enable row level security;
alter table public.product_picks enable row level security;
alter table public.plans enable row level security;
alter table public.list_state enable row level security;
