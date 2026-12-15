// JSON response helpers. Every response carries the shared CORS headers so
// browser clients always get a readable status/body, including errors.

import { corsHeaders } from './cors.ts';

export function jsonResponse(
  body: unknown,
  status = 200,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...extraHeaders,
    },
  });
}

export function errorResponse(
  status: number,
  error: string,
  extra: Record<string, unknown> = {},
): Response {
  return jsonResponse({ error, ...extra }, status);
}

export function methodNotAllowed(): Response {
  return jsonResponse({ error: 'method_not_allowed' }, 405, {
    Allow: 'POST, OPTIONS',
  });
}
