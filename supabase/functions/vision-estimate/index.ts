// Edge Function: vision-estimate
//
// POST multipart/form-data (field `image`, JPEG/PNG/WebP, <= 2 MB)
//   -> 200 { candidates: [{ name, portion_g, confidence, match, estimate }], quota }
//      `estimate` is `{ kcal_100g, protein_100g, carb_100g, fat_100g } | null`,
//      a model-provided fallback used by the client only when `match` is null.
//   -> 400 invalid_image, 401 unauthorized, 429 quota_exhausted,
//      502 provider_error, 503 ai_photo_disabled, 504 provider_timeout.
//
// The image is only forwarded inline to Gemini; it is never stored or logged.
// See tech-stack.md §8, prd.md §9 and implementation-plan.md T3.3.

import { corsPreflightResponse } from '../_shared/cors.ts';
import { errorResponse, jsonResponse, methodNotAllowed } from '../_shared/http.ts';
import { authenticate } from '../_shared/supabase.ts';
import { consumeQuota, quotaExhausted, quotaInfo } from '../_shared/quota.ts';
import { findFoodMatch } from '../_shared/match.ts';
import { bytesToBase64, detectImageMime, MAX_IMAGE_BYTES } from '../_shared/image.ts';
import type { FoodRow } from '../_shared/foods.ts';
import {
  callGemini,
  DEFAULT_GEMINI_MODEL,
  parseModelCandidates,
  PROMPT,
  RESPONSE_SCHEMA,
  type NutritionEstimate,
} from '../_shared/gemini.ts';

const QUOTA_FEATURE = 'ai_photo';
const QUOTA_LIMIT = 5;

interface CandidateResponse {
  name: string;
  portion_g: number;
  confidence: number;
  match: FoodRow | null;
  estimate: NutritionEstimate | null;
}

async function handle(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return corsPreflightResponse();
  if (req.method !== 'POST') return methodNotAllowed();

  // 1. Verify the caller's JWT.
  let auth;
  try {
    auth = await authenticate(req);
  } catch {
    console.error('vision-estimate: failed to initialise Supabase clients');
    return errorResponse(500, 'internal_error');
  }
  if (!auth) return errorResponse(401, 'unauthorized');

  // Kill switch.
  if (Deno.env.get('AI_PHOTO_ENABLED') === 'false') {
    return errorResponse(503, 'ai_photo_disabled');
  }

  // 2. Read and validate the multipart image (field `image`).
  const contentType = req.headers.get('Content-Type') ?? '';
  if (!contentType.toLowerCase().startsWith('multipart/form-data')) {
    return errorResponse(400, 'invalid_image');
  }
  const contentLengthRaw = req.headers.get('Content-Length');
  if (contentLengthRaw !== null) {
    const contentLength = Number(contentLengthRaw);
    // Generous cap: 2 MB image + multipart overhead. Avoids buffering huge bodies.
    if (Number.isFinite(contentLength) && contentLength > MAX_IMAGE_BYTES + 1024 * 1024) {
      return errorResponse(400, 'invalid_image');
    }
  }

  let form: FormData;
  try {
    form = await req.formData();
  } catch {
    return errorResponse(400, 'invalid_image');
  }
  const fileValue = form.get('image');
  if (!fileValue || typeof fileValue === 'string') {
    return errorResponse(400, 'invalid_image');
  }
  const file = fileValue as File;
  if (typeof file.size !== 'number' || file.size <= 0 || file.size > MAX_IMAGE_BYTES) {
    return errorResponse(400, 'invalid_image');
  }

  let bytes: Uint8Array;
  try {
    bytes = new Uint8Array(await file.arrayBuffer());
  } catch {
    return errorResponse(400, 'invalid_image');
  }
  if (bytes.length === 0 || bytes.length > MAX_IMAGE_BYTES) {
    return errorResponse(400, 'invalid_image');
  }
  const mime = detectImageMime(bytes);
  if (!mime) return errorResponse(400, 'invalid_image');

  // Provider configuration. Checked before consuming quota so a misconfigured
  // server does not burn a user's daily allowance.
  const apiKey = (Deno.env.get('GEMINI_API_KEY') ?? '').trim();
  if (apiKey.length === 0) {
    console.error('vision-estimate: GEMINI_API_KEY is not configured');
    return errorResponse(502, 'provider_error');
  }
  const model = (Deno.env.get('GEMINI_MODEL') ?? '').trim() || DEFAULT_GEMINI_MODEL;

  // 3. Consume daily quota (user-scoped client so auth.uid() resolves).
  let quota;
  try {
    quota = await consumeQuota(auth.userClient, QUOTA_FEATURE, QUOTA_LIMIT);
  } catch {
    console.error('vision-estimate: consume_quota failed');
    return errorResponse(500, 'internal_error');
  }
  if (!quota.allowed) {
    return errorResponse(429, 'quota_exhausted', { quota: quotaExhausted(quota) });
  }

  // 4. Call Gemini with the inline image (never logged, never stored).
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
  const geminiBody = JSON.stringify({
    contents: [
      {
        role: 'user',
        parts: [
          { text: PROMPT },
          { inline_data: { mime_type: mime, data: bytesToBase64(bytes) } },
        ],
      },
    ],
    generationConfig: {
      responseMimeType: 'application/json',
      responseSchema: RESPONSE_SCHEMA,
      temperature: 0.2,
      topP: 0.8,
    },
  });

  const result = await callGemini(url, geminiBody);
  if (!result.ok) {
    if (result.kind === 'timeout') return errorResponse(504, 'provider_timeout');
    return errorResponse(502, 'provider_error');
  }

  // 5. Validate and normalize the model output.
  const items = parseModelCandidates(result.text);
  if (items === null) {
    console.error('vision-estimate: Gemini returned an unusable payload');
    return errorResponse(502, 'provider_error');
  }

  // 6. Match each candidate to foods_global (service role).
  const candidates: CandidateResponse[] = await Promise.all(
    items.map(async (item) => ({
      name: item.name,
      portion_g: item.portion_g,
      confidence: item.confidence,
      match: await findFoodMatch(auth.serviceClient, item.name),
      estimate: item.estimate,
    })),
  );

  // 7. Return candidates + quota info.
  return jsonResponse({ candidates, quota: quotaInfo(quota) });
}

Deno.serve(async (req) => {
  try {
    return await handle(req);
  } catch {
    console.error('vision-estimate: unhandled error');
    return errorResponse(500, 'internal_error');
  }
});
