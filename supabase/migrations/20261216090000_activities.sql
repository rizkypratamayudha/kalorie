-- ----------------------------------------------------------------------------
-- Activity log (MET-based calorie burn) for the Kaloriku app.
-- ----------------------------------------------------------------------------
-- Each row snapshots the activity name, MET, duration, body weight and the
-- computed burned calories, so later preset/weight changes never rewrite
-- history. Soft deletes keep local-first sync tombstones intact.

create table public.activities (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  activity_name text not null check (char_length(activity_name) between 1 and 80),
  met numeric not null check (met > 0 and met <= 30),
  duration_min int not null check (duration_min between 1 and 1440),
  weight_kg numeric(5, 2) not null check (weight_kg between 20 and 400),
  kcal_burned int not null check (kcal_burned >= 0),
  logged_date date not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Diary/day reads of a user's live activities.
create index activities_user_date_idx
  on public.activities (user_id, logged_date desc)
  where deleted_at is null;

create trigger activities_set_updated_at
  before update on public.activities
  for each row execute function public.set_updated_at();

alter table public.activities enable row level security;

create policy activities_owner on public.activities
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Supabase Cloud does not grant DML on new public tables by default.
grant select, insert, update, delete on public.activities to authenticated;
grant select, insert, update, delete on public.activities to service_role;
