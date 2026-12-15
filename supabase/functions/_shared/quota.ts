// Daily quota helper around the `consume_quota(p_feature, p_limit)` RPC.
//
// The RPC must be called with the user-scoped client so auth.uid() resolves.
// It atomically increments the caller's Jakarta-day counter up to `p_limit`
// and returns { allowed, used, limit }.

import type { SupabaseClient } from 'jsr:@supabase/supabase-js@2';

export interface QuotaResult {
  allowed: boolean;
  used: number;
  limit: number;
}

export interface QuotaInfo {
  limit: number;
  used: number;
  remaining: number;
}

export class QuotaRpcError extends Error {
  constructor() {
    super('consume_quota failed');
    this.name = 'QuotaRpcError';
  }
}

export async function consumeQuota(
  userClient: SupabaseClient,
  feature: string,
  limit: number,
): Promise<QuotaResult> {
  const { data, error } = await userClient.rpc('consume_quota', {
    p_feature: feature,
    p_limit: limit,
  });
  if (error) throw new QuotaRpcError();

  let parsed: unknown = data;
  if (typeof parsed === 'string') {
    try {
      parsed = JSON.parse(parsed);
    } catch {
      throw new QuotaRpcError();
    }
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new QuotaRpcError();
  }

  const record = parsed as Record<string, unknown>;
  if (typeof record.allowed !== 'boolean') throw new QuotaRpcError();
  if (typeof record.used !== 'number' || !Number.isFinite(record.used) || record.used < 0) {
    throw new QuotaRpcError();
  }
  const used = Math.floor(record.used);
  const effectiveLimit =
    typeof record.limit === 'number' && Number.isFinite(record.limit) && record.limit > 0
      ? Math.floor(record.limit)
      : limit;

  return { allowed: record.allowed, used, limit: effectiveLimit };
}

/** Quota info for a successful (allowed) call. */
export function quotaInfo(quota: QuotaResult): QuotaInfo {
  return {
    limit: quota.limit,
    used: quota.used,
    remaining: Math.max(0, quota.limit - quota.used),
  };
}

/** Quota info for a denied call (429 quota_exhausted). */
export function quotaExhausted(quota: QuotaResult): QuotaInfo {
  return {
    limit: quota.limit,
    used: quota.used,
    remaining: 0,
  };
}
