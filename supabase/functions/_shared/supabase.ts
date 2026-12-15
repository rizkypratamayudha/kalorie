// Supabase client factories and JWT verification shared by the functions.
//
// Two clients are used:
//   * userClient    — anon/publishable key + the caller's Authorization header.
//                     Used for auth.getUser() and consume_quota so auth.uid()
//                     resolves to the caller.
//   * serviceClient — service-role key. Used only for foods_global cache rows
//                     (RLS would otherwise block writes from users).
//
// The Supabase CLI injects SUPABASE_URL / SUPABASE_ANON_KEY /
// SUPABASE_SERVICE_ROLE_KEY when serving functions locally. Fallback names
// cover newer publishable/secret key naming. Nothing is hardcoded.

import { createClient, type SupabaseClient, type User } from 'jsr:@supabase/supabase-js@2';

function firstEnv(names: string[]): string | undefined {
  for (const name of names) {
    const value = Deno.env.get(name);
    if (value !== undefined && value.trim().length > 0) return value;
  }
  return undefined;
}

export interface SupabaseConfig {
  url: string;
  anonKey: string;
  serviceRoleKey: string;
}

export function getSupabaseConfig(): SupabaseConfig {
  const url = firstEnv(['SUPABASE_URL']);
  const anonKey = firstEnv(['SUPABASE_ANON_KEY', 'SUPABASE_PUBLISHABLE_KEY']);
  const serviceRoleKey = firstEnv(['SUPABASE_SERVICE_ROLE_KEY', 'SUPABASE_SECRET_KEY']);
  if (!url || !anonKey || !serviceRoleKey) {
    // Do not include values in the error message.
    throw new Error('Supabase environment is not configured');
  }
  return {
    url: url.replace(/\/+$/, ''),
    anonKey,
    serviceRoleKey,
  };
}

export interface AuthContext {
  user: User;
  userClient: SupabaseClient;
  serviceClient: SupabaseClient;
}

export function getBearerToken(req: Request): string | null {
  const header = req.headers.get('Authorization') ?? req.headers.get('authorization');
  if (!header) return null;
  const match = /^Bearer\s+(\S+)$/i.exec(header.trim());
  return match ? match[1] : null;
}

/**
 * Verifies the caller's Supabase user JWT via auth.getUser().
 * Returns null when the Authorization header is missing, malformed or invalid.
 */
export async function authenticate(req: Request): Promise<AuthContext | null> {
  const token = getBearerToken(req);
  if (!token) return null;

  const config = getSupabaseConfig();
  const userClient = createClient(config.url, config.anonKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
    global: {
      headers: { Authorization: `Bearer ${token}` },
    },
  });

  const { data, error } = await userClient.auth.getUser(token);
  if (error || !data?.user) return null;

  const serviceClient = createClient(config.url, config.serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });

  return { user: data.user, userClient, serviceClient };
}
