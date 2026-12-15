-- ----------------------------------------------------------------------------
-- Explicit table privileges for API roles.
-- ----------------------------------------------------------------------------
-- Supabase Cloud's default privileges for tables created in `public` no longer
-- include SELECT/INSERT/UPDATE/DELETE for the API roles, so the grants must be
-- declared in migrations. RLS policies remain the security boundary.

-- Signed-in users: owner CRUD on their own tables (filtered by RLS policies).
grant select, insert, update, delete
  on public.profiles,
     public.foods_user,
     public.entries,
     public.weight_logs,
     public.favorites
  to authenticated;

-- Signed-in users: read-only shared/catalog tables (writes go through RPCs or
-- Edge Functions using the service role).
grant select
  on public.foods_global,
     public.catalog_state,
     public.usage_daily,
     public.entitlements
  to authenticated;

-- Edge Functions and maintenance tooling bypass RLS but still need SQL
-- privileges on every table in the public schema.
grant select, insert, update, delete on all tables in schema public to service_role;

-- Anonymous callers have no direct table access; everything requires auth.
revoke all on all tables in schema public from anon;
