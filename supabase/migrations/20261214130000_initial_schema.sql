-- ============================================================================
-- Kalori — initial database schema
-- ============================================================================
-- Creates the complete Postgres surface described in tech-stack.md §6:
--   * tables, checks and defaults (§6.1)
--   * lookup and sync indexes (§6.2)
--   * server-side `updated_at` triggers (§6.3)
--   * row level security and owner policies (§6.4)
--   * the `consume_quota` RPC used by the Edge Functions (§6.5)
--
-- Conventions:
--   * Every user-owned row is scoped to `auth.uid()`; RLS is the security
--     boundary, the publishable (anon) key is public by design.
--   * Deletes are soft (`deleted_at`) so local-first clients can sync them.
--   * `updated_at` is always stamped by the server, never by the client.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Extensions
-- ----------------------------------------------------------------------------
-- Supabase keeps extensions in their own `extensions` schema so they are not
-- exposed through the Data API (`public`) schema.
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;

-- ----------------------------------------------------------------------------
-- 2. Helper functions
-- ----------------------------------------------------------------------------

-- Keeps `updated_at` authoritative on the server. Attached to every table the
-- client may edit (see section 6).
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

comment on function public.set_updated_at() is
  'BEFORE UPDATE trigger that stamps updated_at with the server clock.';

-- ----------------------------------------------------------------------------
-- 3. Tables (§6.1)
-- ----------------------------------------------------------------------------

-- Profile and nutrition targets. One row per auth user, created during
-- onboarding; `id` is the auth user id, so there is no separate surrogate key.
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  sex text not null check (sex in ('male', 'female')),
  birth_date date not null,
  height_cm int not null check (height_cm between 100 and 250),
  activity_level text not null check (
    activity_level in ('sedentary', 'light', 'moderate', 'active', 'very_active')
  ),
  goal_type text not null check (goal_type in ('lose', 'maintain', 'gain')),
  goal_rate_kg_week numeric(3, 2),
  target_kcal int not null check (target_kcal > 0),
  protein_g int not null,
  carb_g int not null,
  fat_g int not null,
  locale text not null default 'id-ID',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Shared food catalog (TKPI import, Open Food Facts cache). Read-only for
-- clients; only server-side jobs (service role) write here.
create table public.foods_global (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  brand text,
  barcode text,
  kcal_100g numeric not null,
  protein_100g numeric not null default 0,
  carb_100g numeric not null default 0,
  fat_100g numeric not null default 0,
  fiber_100g numeric,
  servings jsonb not null default '[]', -- [{"label":"centong","grams":100}]
  category text,
  source text not null check (source in ('tkpi', 'off', 'admin')),
  verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- User-created foods. Owner-only, synced with the same pull/push rules as the
-- other user tables.
create table public.foods_user (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  barcode text,
  kcal_100g numeric not null,
  protein_100g numeric not null default 0,
  carb_100g numeric not null default 0,
  fat_100g numeric not null default 0,
  fiber_100g numeric,
  servings jsonb not null default '[]',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Diary entries. Effectively append-only; nutrition values are snapshotted at
-- log time so later edits to a food do not rewrite history. `id` is generated
-- on the client so the row can be written offline before it is ever synced.
create table public.entries (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  food_type text not null check (food_type in ('global', 'user')),
  food_id uuid,
  name_snapshot text not null,
  kcal numeric not null,
  protein numeric not null default 0,
  carb numeric not null default 0,
  fat numeric not null default 0,
  qty_g numeric not null check (qty_g > 0),
  portion_label text,
  meal text not null check (meal in ('breakfast', 'lunch', 'dinner', 'snack')),
  logged_date date not null,
  source text not null check (source in ('manual', 'barcode', 'ai')),
  ai_confidence numeric,
  client_created_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Body weight. One measurement per user per day (unique constraint below).
create table public.weight_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  weight_kg numeric(5, 2) not null check (weight_kg between 20 and 400),
  logged_date date not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, logged_date)
);

-- Favorites are a set: composite primary key makes insert/delete idempotent
-- for sync. `food_type` + `food_id` is a polymorphic reference (global or
-- user food), so no single FK can be declared.
create table public.favorites (
  user_id uuid not null references auth.users (id) on delete cascade,
  food_type text not null check (food_type in ('global', 'user')),
  food_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (user_id, food_type, food_id)
);

-- Generic per-user daily quota counters (AI photo, barcode). Written only by
-- the security-definer `consume_quota` RPC; clients can read their own rows.
create table public.usage_daily (
  user_id uuid not null references auth.users (id) on delete cascade,
  feature text not null,
  day date not null,
  count int not null default 0,
  primary key (user_id, feature, day)
);

-- Prepared monetization seam: nothing is written here in v1. Clients may only
-- read their own row, server-side billing jobs own the data.
create table public.entitlements (
  user_id uuid primary key references auth.users (id) on delete cascade,
  tier text not null default 'free' check (tier in ('free', 'pro')),
  expires_at timestamptz,
  provider text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Single-row catalog version marker. Clients compare `version` against their
-- local copy to decide whether to pull `foods_global` deltas (§7.5).
create table public.catalog_state (
  id int primary key default 1 check (id = 1),
  version int not null default 1,
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 4. Indexes (§6.2)
-- ----------------------------------------------------------------------------

-- Diary reads per user/day (partial: soft-deleted rows are never listed).
create index entries_user_date_idx on public.entries (user_id, logged_date desc)
  where deleted_at is null;

-- Weight chart reads and the unique-per-day merge.
create index weight_user_date_idx on public.weight_logs (user_id, logged_date desc);

-- Trigram search over catalog names, e.g. similarity() > 0.45 matching in the
-- AI photo flow (§8). The opclass lives in the `extensions` schema because
-- pg_trgm is installed there.
create index foods_global_name_trgm_idx on public.foods_global
  using gin (name extensions.gin_trgm_ops);

-- Prefix/name lookups inside a single user's custom foods.
create index foods_user_user_name_idx on public.foods_user (user_id, name);

-- Barcode lookup must return at most one live row per barcode.
create unique index foods_global_barcode_key on public.foods_global (barcode)
  where barcode is not null and deleted_at is null;

-- Delta pull cursor for the catalog (§7.5).
create index foods_global_updated_idx on public.foods_global (updated_at);

-- ----------------------------------------------------------------------------
-- 5. Triggers (§6.3)
-- ----------------------------------------------------------------------------
-- One trigger per table that clients may update. `catalog_state` is bumped by
-- the server job that imports the catalog, so it is handled there.

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

create trigger foods_user_set_updated_at
  before update on public.foods_user
  for each row execute function public.set_updated_at();

create trigger entries_set_updated_at
  before update on public.entries
  for each row execute function public.set_updated_at();

create trigger weight_logs_set_updated_at
  before update on public.weight_logs
  for each row execute function public.set_updated_at();

create trigger entitlements_set_updated_at
  before update on public.entitlements
  for each row execute function public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 6. Row level security (§6.4)
-- ----------------------------------------------------------------------------
-- RLS is the security boundary: the publishable key is public, so every table
-- must deny by default and grant only what the signed-in user owns.

alter table public.profiles enable row level security;
alter table public.foods_global enable row level security;
alter table public.foods_user enable row level security;
alter table public.entries enable row level security;
alter table public.weight_logs enable row level security;
alter table public.favorites enable row level security;
alter table public.usage_daily enable row level security;
alter table public.entitlements enable row level security;
alter table public.catalog_state enable row level security;

-- Owner policies: full CRUD, restricted to the authenticated owner.

create policy profiles_owner on public.profiles
  for all to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

create policy foods_user_owner on public.foods_user
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy entries_owner on public.entries
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy weight_logs_owner on public.weight_logs
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy favorites_owner on public.favorites
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Read-only for the owner: writes go through security-definer RPCs / jobs.

create policy usage_daily_select_own on public.usage_daily
  for select to authenticated
  using (auth.uid() = user_id);

create policy entitlements_select_own on public.entitlements
  for select to authenticated
  using (auth.uid() = user_id);

-- Shared read-only tables. No INSERT/UPDATE/DELETE policy exists for these,
-- so clients cannot modify them even with a valid JWT.

create policy foods_global_read on public.foods_global
  for select to authenticated
  using (true);

create policy catalog_state_read on public.catalog_state
  for select to authenticated
  using (true);

-- ----------------------------------------------------------------------------
-- 7. Quota RPC (§6.5)
-- ----------------------------------------------------------------------------
-- Atomically consumes one unit of a per-user daily quota. The day is the
-- Jakarta calendar day (UTC+7) regardless of the server time zone. Runs as
-- the definer so it can insert/update `usage_daily`, which has no client write
-- policy. Returns {"allowed": bool, "used": int, "limit": int}.

create or replace function public.consume_quota(p_feature text, p_limit int)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_day date := (now() at time zone 'Asia/Jakarta')::date;
  v_count int;
begin
  -- Make sure the row exists so a denied attempt can still report usage.
  insert into usage_daily (user_id, feature, day, count)
  values (auth.uid(), p_feature, v_day, 0)
  on conflict (user_id, feature, day) do nothing;

  -- Increment only while under the limit; no row is returned at the limit.
  update usage_daily
     set count = count + 1
   where user_id = auth.uid() and feature = p_feature
     and day = v_day and count < p_limit
  returning count into v_count;

  if v_count is null then
    select count into v_count from usage_daily
     where user_id = auth.uid() and feature = p_feature and day = v_day;
    return jsonb_build_object('allowed', false, 'used', coalesce(v_count, 0), 'limit', p_limit);
  end if;

  return jsonb_build_object('allowed', true, 'used', v_count, 'limit', p_limit);
end;
$$;

comment on function public.consume_quota(text, int) is
  'Atomically consumes one unit of the caller''s daily quota for p_feature.';

-- Only signed-in users may call it; `public` and `anon` must not, otherwise a
-- caller without a JWT could write rows with a null user_id.
revoke execute on function public.consume_quota(text, int) from public;
revoke execute on function public.consume_quota(text, int) from anon;
grant execute on function public.consume_quota(text, int) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. Seed data
-- ----------------------------------------------------------------------------

-- Exactly one catalog_state row (id = 1) so clients can always read a version.
insert into public.catalog_state (id, version)
values (1, 1)
on conflict (id) do nothing;
