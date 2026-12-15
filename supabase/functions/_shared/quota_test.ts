import { assertEquals, assertRejects } from 'jsr:@std/assert@1';
import type { SupabaseClient } from 'jsr:@supabase/supabase-js@2';
import { consumeQuota, QuotaRpcError, quotaExhausted, quotaInfo } from './quota.ts';

function fakeClient(
  result: { data?: unknown; error?: unknown },
  calls: unknown[] = [],
): SupabaseClient {
  return {
    rpc: (fn: string, args: unknown) => {
      calls.push({ fn, args });
      return Promise.resolve(result);
    },
  } as unknown as SupabaseClient;
}

Deno.test('consumeQuota calls consume_quota with feature and limit and parses result', async () => {
  const calls: unknown[] = [];
  const client = fakeClient({ data: { allowed: true, used: 2, limit: 5 }, error: null }, calls);
  const quota = await consumeQuota(client, 'ai_photo', 5);
  assertEquals(quota, { allowed: true, used: 2, limit: 5 });
  assertEquals(calls, [{ fn: 'consume_quota', args: { p_feature: 'ai_photo', p_limit: 5 } }]);
});

Deno.test('consumeQuota parses stringified jsonb and denied result', async () => {
  const client = fakeClient({ data: '{"allowed":false,"used":5,"limit":5}', error: null });
  assertEquals(await consumeQuota(client, 'ai_photo', 5), {
    allowed: false,
    used: 5,
    limit: 5,
  });
});

Deno.test('consumeQuota throws QuotaRpcError on rpc error or malformed payload', async () => {
  await assertRejects(
    () => consumeQuota(fakeClient({ data: null, error: { message: 'x' } }), 'ai_photo', 5),
    QuotaRpcError,
  );
  await assertRejects(
    () => consumeQuota(fakeClient({ data: { allowed: 'yes' }, error: null }), 'ai_photo', 5),
    QuotaRpcError,
  );
  await assertRejects(
    () => consumeQuota(fakeClient({ data: null, error: null }), 'ai_photo', 5),
    QuotaRpcError,
  );
});

Deno.test('quotaInfo and quotaExhausted compute remaining', () => {
  assertEquals(quotaInfo({ allowed: true, used: 1, limit: 5 }), {
    limit: 5,
    used: 1,
    remaining: 4,
  });
  assertEquals(quotaInfo({ allowed: true, used: 5, limit: 5 }), {
    limit: 5,
    used: 5,
    remaining: 0,
  });
  assertEquals(quotaExhausted({ allowed: false, used: 5, limit: 5 }), {
    limit: 5,
    used: 5,
    remaining: 0,
  });
  assertEquals(quotaExhausted({ allowed: false, used: 60, limit: 60 }), {
    limit: 60,
    used: 60,
    remaining: 0,
  });
});
