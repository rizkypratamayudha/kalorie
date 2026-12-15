-- Automatically bumps catalog_state.version whenever the shared
-- foods_global catalog changes (seed imports, barcode-lookup OFF cache
-- inserts, admin edits). Clients compare their local catalog_version against
-- this value and pull the foods_global delta via CatalogSync.
--
-- Statement-level so a batched upsert of N rows bumps the version once per
-- statement instead of N times. The function runs as the table owner
-- (security definer) because catalog_state has no client-facing UPDATE
-- policy; execute is revoked from client roles since only the trigger calls
-- it.

create or replace function public.bump_catalog_state()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.catalog_state
     set version = version + 1,
         updated_at = now()
   where id = 1;
  return null;
end;
$$;

revoke all on function public.bump_catalog_state() from public, anon, authenticated;

drop trigger if exists foods_global_bump_catalog_state on public.foods_global;

create trigger foods_global_bump_catalog_state
  after insert or update or delete on public.foods_global
  for each statement
  execute function public.bump_catalog_state();
