// Edge Function: delete-account
//
// POST (Authorization: Bearer <user access token>)
//   -> 200 { deleted: true }
//   -> 401 { error: "unauthorized" }  (missing/invalid JWT)
//   -> 500 { error: "delete_failed" } (auth admin delete failed)
//
// Deletes the authenticated user via the service-role Auth Admin API. Every
// user-owned table references auth.users(id) ON DELETE CASCADE, so profiles,
// foods_user, entries, weight_logs, favorites, usage_daily and entitlements are
// removed in the same transaction. Shared tables (foods_global, catalog_state)
// have no FK to auth.users and are never touched.
//
// See tech-stack.md §12 and implementation-plan.md T4.4.

import { corsPreflightResponse } from '../_shared/cors.ts';
import { errorResponse, jsonResponse, methodNotAllowed } from '../_shared/http.ts';
import { authenticate } from '../_shared/supabase.ts';

async function handle(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return corsPreflightResponse();
  if (req.method !== 'POST') return methodNotAllowed();

  // 1. Verify the caller's JWT.
  let auth;
  try {
    auth = await authenticate(req);
  } catch {
    console.error('delete-account: failed to initialise Supabase clients');
    return errorResponse(500, 'internal_error');
  }
  if (!auth) return errorResponse(401, 'unauthorized');

  // 2. Delete the auth user (cascades every user-owned row). Never log tokens.
  const { error } = await auth.serviceClient.auth.admin.deleteUser(auth.user.id);
  if (error) {
    console.error('delete-account: admin deleteUser failed', {
      status: error.status ?? null,
      code: error.code ?? null,
    });
    return errorResponse(500, 'delete_failed');
  }

  return jsonResponse({ deleted: true });
}

Deno.serve(async (req) => {
  try {
    return await handle(req);
  } catch {
    console.error('delete-account: unhandled error');
    return errorResponse(500, 'internal_error');
  }
});
