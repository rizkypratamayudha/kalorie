// Shared CORS headers for the Kalori Edge Functions.
//
// Origin is `*` for now (local dev + PWA); tighten to the app origin once the
// production domain is fixed. The allowed request headers match what
// supabase-js sends from the Flutter client.

export const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Max-Age': '86400',
};

export function corsPreflightResponse(): Response {
  return new Response(null, { status: 204, headers: corsHeaders });
}
