// Shared CORS headers for the Kaloriku Edge Functions.
//
// Set `ALLOWED_ORIGIN` in Supabase Edge Function secrets for production
// (e.g. `https://kaloriku.my.id`). Falls back to `*` when unset for local dev.
// The allowed request headers match what supabase-js sends from the Flutter client.

const configuredOrigin = (Deno.env.get('ALLOWED_ORIGIN') ?? '').trim();
const allowOrigin = configuredOrigin.length > 0 ? configuredOrigin : '*';

export const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': allowOrigin,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Max-Age': '86400',
  ...(allowOrigin !== '*' ? { Vary: 'Origin' } : {}),
};

export function corsPreflightResponse(): Response {
  return new Response(null, { status: 204, headers: corsHeaders });
}
