import { assertEquals } from 'jsr:@std/assert@1';
import {
  callGemini,
  extractCandidateText,
  parseModelCandidates,
  parseNutritionEstimate,
  PROMPT,
  RESPONSE_SCHEMA,
} from './gemini.ts';

Deno.test('parseModelCandidates parses JSON, sorts by confidence and caps at 3', () => {
  const text = JSON.stringify({
    items: [
      { name: 'kerupuk', portion_g: 15, confidence: 0.5 },
      { name: 'nasi goreng', portion_g: 300, confidence: 0.95 },
      { name: 'telur mata sapi', portion_g: 50, confidence: 0.8 },
      { name: 'ayam goreng', portion_g: 90, confidence: 0.7 },
    ],
  });
  assertEquals(parseModelCandidates(text), [
    { name: 'nasi goreng', portion_g: 300, confidence: 0.95, estimate: null },
    { name: 'telur mata sapi', portion_g: 50, confidence: 0.8, estimate: null },
    { name: 'ayam goreng', portion_g: 90, confidence: 0.7, estimate: null },
  ]);
});

Deno.test('parseModelCandidates strips code fences and surrounding prose', () => {
  const fenced =
    '```json\n{"items":[{"name":"tempe orek","portion_g":100,"confidence":0.9}]}\n```';
  assertEquals(parseModelCandidates(fenced), [
    { name: 'tempe orek', portion_g: 100, confidence: 0.9, estimate: null },
  ]);

  const prose =
    'Berikut hasilnya: {"items":[{"name":"soto ayam","portion_g":250,"confidence":0.6}]} Selesai.';
  assertEquals(parseModelCandidates(prose), [
    { name: 'soto ayam', portion_g: 250, confidence: 0.6, estimate: null },
  ]);
});

Deno.test('parseModelCandidates clamps confidence, accepts numeric strings, drops invalid entries', () => {
  const text = JSON.stringify({
    items: [
      { name: '  nasi putih  ', portion_g: '150', confidence: 1.7 },
      { name: 'ayam geprek', portion_g: 90, confidence: -0.2 },
      { name: '', portion_g: 100, confidence: 0.5 },
      { name: 'tanpa porsi', portion_g: 0, confidence: 0.9 },
      { name: 'porsi negatif', portion_g: -5, confidence: 0.9 },
      { name: 'tanpa confidence', portion_g: 100 },
      { name: 123, portion_g: 100, confidence: 0.9 },
      null,
      'string',
      { name: 'pecel', portion_g: 200, confidence: 0.4 },
    ],
  });
  assertEquals(parseModelCandidates(text), [
    { name: 'nasi putih', portion_g: 150, confidence: 1, estimate: null },
    { name: 'pecel', portion_g: 200, confidence: 0.4, estimate: null },
    { name: 'ayam geprek', portion_g: 90, confidence: 0, estimate: null },
  ]);
});

Deno.test('parseModelCandidates handles empty result, bare array and invalid payloads', () => {
  assertEquals(parseModelCandidates('{"items":[]}'), []);
  assertEquals(
    parseModelCandidates('[{"name":"apel","portion_g":100,"confidence":0.8}]'),
    [{ name: 'apel', portion_g: 100, confidence: 0.8, estimate: null }],
  );
  assertEquals(parseModelCandidates('bukan json'), null);
  assertEquals(parseModelCandidates('{"foo":[]}'), null);
  assertEquals(parseModelCandidates('{"items":"nope"}'), null);
});

Deno.test('parseModelCandidates parses per-100g estimates and partial fields', () => {
  const text = JSON.stringify({
    items: [
      {
        name: 'sate ayam',
        portion_g: 150,
        confidence: 0.9,
        estimate_kcal_100g: 220,
        estimate_protein_100g: '18.5',
        estimate_carb_100g: 12,
        estimate_fat_100g: 10.5,
      },
      { name: 'tanpa estimasi', portion_g: 100, confidence: 0.8 },
      {
        name: 'estimasi sebagian',
        portion_g: 100,
        confidence: 0.7,
        estimate_kcal_100g: 150,
        estimate_protein_100g: -5,
        estimate_carb_100g: 'nope',
      },
    ],
  });
  assertEquals(parseModelCandidates(text), [
    {
      name: 'sate ayam',
      portion_g: 150,
      confidence: 0.9,
      estimate: {
        kcal_100g: 220,
        protein_100g: 18.5,
        carb_100g: 12,
        fat_100g: 10.5,
      },
    },
    { name: 'tanpa estimasi', portion_g: 100, confidence: 0.8, estimate: null },
    {
      name: 'estimasi sebagian',
      portion_g: 100,
      confidence: 0.7,
      estimate: { kcal_100g: 150, protein_100g: 0, carb_100g: 0, fat_100g: 0 },
    },
  ]);
});

Deno.test('parseModelCandidates returns null estimate when all estimate fields are invalid and clamps negatives', () => {
  const text = JSON.stringify({
    items: [
      {
        name: 'invalid semua',
        portion_g: 100,
        confidence: 0.9,
        estimate_kcal_100g: 'x',
        estimate_protein_100g: null,
        estimate_carb_100g: '',
        estimate_fat_100g: true,
      },
      {
        name: 'negatif',
        portion_g: 50,
        confidence: 0.8,
        estimate_kcal_100g: -10,
        estimate_protein_100g: -1,
        estimate_carb_100g: -2,
        estimate_fat_100g: -3,
      },
      {
        name: 'nol',
        portion_g: 50,
        confidence: 0.7,
        estimate_kcal_100g: 0,
        estimate_protein_100g: 0,
        estimate_carb_100g: 0,
        estimate_fat_100g: 0,
      },
    ],
  });
  assertEquals(parseModelCandidates(text), [
    { name: 'invalid semua', portion_g: 100, confidence: 0.9, estimate: null },
    {
      name: 'negatif',
      portion_g: 50,
      confidence: 0.8,
      estimate: { kcal_100g: 0, protein_100g: 0, carb_100g: 0, fat_100g: 0 },
    },
    {
      name: 'nol',
      portion_g: 50,
      confidence: 0.7,
      estimate: { kcal_100g: 0, protein_100g: 0, carb_100g: 0, fat_100g: 0 },
    },
  ]);
});

Deno.test('parseNutritionEstimate clamps ranges and fixes macro-inconsistent calories', () => {
  assertEquals(
    parseNutritionEstimate({
      estimate_kcal_100g: 500,
      estimate_protein_100g: 20,
      estimate_carb_100g: 10,
      estimate_fat_100g: 5,
    }),
    { kcal_100g: 165, protein_100g: 20, carb_100g: 10, fat_100g: 5 },
  );
  assertEquals(
    parseNutritionEstimate({
      estimate_kcal_100g: 1500,
      estimate_protein_100g: 150,
      estimate_carb_100g: 120,
      estimate_fat_100g: 300,
    }),
    { kcal_100g: 900, protein_100g: 100, carb_100g: 100, fat_100g: 100 },
  );
  // A kcal-only estimate is preserved (no macro data to correct it with).
  assertEquals(
    parseNutritionEstimate({ estimate_kcal_100g: 180 }),
    { kcal_100g: 180, protein_100g: 0, carb_100g: 0, fat_100g: 0 },
  );
});

Deno.test('parseModelCandidates clamps portions above 2000 g', () => {
  const text = JSON.stringify({
    items: [{ name: 'nasi putih', portion_g: 3500, confidence: 0.8 }],
  });
  assertEquals(parseModelCandidates(text), [
    { name: 'nasi putih', portion_g: 2000, confidence: 0.8, estimate: null },
  ]);
});

Deno.test('PROMPT and RESPONSE_SCHEMA request per-100g fallback estimates', () => {
  assertEquals(PROMPT.includes('Indonesia'), true);
  assertEquals(PROMPT.includes('per 100 g'), true);
  assertEquals(PROMPT.includes('database'), true);
  assertEquals(PROMPT.includes('Jangan menebak kalori'), false);

  const itemSchema = RESPONSE_SCHEMA.properties.items.items;
  const fields = [
    'estimate_kcal_100g',
    'estimate_protein_100g',
    'estimate_carb_100g',
    'estimate_fat_100g',
  ] as const;
  for (const field of fields) {
    assertEquals(itemSchema.properties[field], { type: 'NUMBER' });
    assertEquals(itemSchema.required.includes(field), true);
    assertEquals(PROMPT.includes(field), true);
  }
});

Deno.test('extractCandidateText concatenates non-thought parts', () => {
  const payload = {
    candidates: [
      {
        content: {
          parts: [
            { text: '{"items":' },
            { thought: true, text: 'internal reasoning' },
            { text: '[]}' },
          ],
        },
      },
    ],
  };
  assertEquals(extractCandidateText(payload), '{"items":[]}');
  assertEquals(extractCandidateText({ candidates: [] }), null);
  assertEquals(
    extractCandidateText({ candidates: [{ content: { parts: [{ text: '   ' }] } }] }),
    null,
  );
  assertEquals(extractCandidateText(null), null);
});

function geminiResponse(text: string): Response {
  return new Response(
    JSON.stringify({ candidates: [{ content: { parts: [{ text }] } }] }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
}

async function withMockServer(
  handler: (req: Request, attempt: number) => Response | Promise<Response>,
  testFn: (url: string, getAttempts: () => number) => Promise<void>,
): Promise<void> {
  let attempts = 0;
  const server = Deno.serve({ hostname: '127.0.0.1', port: 0 }, (req) => {
    attempts += 1;
    return handler(req, attempts);
  });
  const port = (server.addr as Deno.NetAddr).port;
  try {
    await testFn(`http://127.0.0.1:${port}/mock`, () => attempts);
  } finally {
    await server.shutdown();
  }
}

Deno.test('callGemini returns text on 200 response', async () => {
  await withMockServer(
    () => geminiResponse('{"items":[]}'),
    async (url, getAttempts) => {
      const result = await callGemini(url, '{}', { timeoutMs: 1000 });
      assertEquals(result, { ok: true, text: '{"items":[]}' });
      assertEquals(getAttempts(), 1);
    },
  );
});

Deno.test('callGemini retries once on 5xx and succeeds', async () => {
  await withMockServer(
    (_req, attempt) =>
      attempt === 1 ? new Response('err', { status: 503 }) : geminiResponse('{"items":[]}'),
    async (url, getAttempts) => {
      const result = await callGemini(url, '{}', { timeoutMs: 1000 });
      assertEquals(result, { ok: true, text: '{"items":[]}' });
      assertEquals(getAttempts(), 2);
    },
  );
});

Deno.test('callGemini fails with provider error after two 5xx responses', async () => {
  await withMockServer(
    () => new Response('err', { status: 500 }),
    async (url, getAttempts) => {
      const result = await callGemini(url, '{}', { timeoutMs: 1000 });
      assertEquals(result, { ok: false, kind: 'provider' });
      assertEquals(getAttempts(), 2);
    },
  );
});

Deno.test('callGemini does not retry 4xx responses', async () => {
  await withMockServer(
    () => new Response('bad request', { status: 400 }),
    async (url, getAttempts) => {
      const result = await callGemini(url, '{}', { timeoutMs: 1000 });
      assertEquals(result, { ok: false, kind: 'provider' });
      assertEquals(getAttempts(), 1);
    },
  );
});

Deno.test('callGemini times out without retrying', async () => {
  await withMockServer(
    async () => {
      await new Promise((resolve) => setTimeout(resolve, 250));
      return geminiResponse('{"items":[]}');
    },
    async (url, getAttempts) => {
      const result = await callGemini(url, '{}', { timeoutMs: 50 });
      assertEquals(result, { ok: false, kind: 'timeout' });
      assertEquals(getAttempts(), 1);
    },
  );
});

Deno.test('callGemini treats unparseable provider output as fatal (no retry)', async () => {
  await withMockServer(
    () => new Response('not json', { status: 200 }),
    async (url, getAttempts) => {
      const result = await callGemini(url, '{}', { timeoutMs: 1000 });
      assertEquals(result, { ok: false, kind: 'provider' });
      assertEquals(getAttempts(), 1);
    },
  );
});

Deno.test('callGemini retries once on network error then returns provider error', async () => {
  const originalFetch = globalThis.fetch;
  let calls = 0;
  globalThis.fetch = (() => {
    calls += 1;
    return Promise.reject(new TypeError('network down'));
  }) as typeof fetch;
  try {
    const result = await callGemini('http://127.0.0.1:1/mock', '{}', { timeoutMs: 1000 });
    assertEquals(result, { ok: false, kind: 'provider' });
    assertEquals(calls, 2);
  } finally {
    globalThis.fetch = originalFetch;
  }
});
