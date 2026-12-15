// Gemini REST client + response parsing for vision-estimate.
//
// Kept free of Supabase/HTTP-handler concerns so the model call and output
// normalization can be unit-tested against a local mock server (no API cost).
// The API key lives only in the request URL passed by the caller; it is never
// logged here.

export const GEMINI_TIMEOUT_MS = 20_000;
export const DEFAULT_GEMINI_MODEL = 'gemini-2.5-flash';
const MAX_CANDIDATES = 3;

export const PROMPT = `Kamu ahli gizi Indonesia. Identifikasi makanan dalam foto.
- Gunakan nama masakan Indonesia apa adanya ("nasi putih", "tempe orek", "ayam geprek").
- Estimasi porsi dalam gram untuk porsi yang terlihat.
- Beri confidence 0 sampai 1.
- Maksimal 3 item, urutkan dari paling yakin.
- Untuk setiap item, berikan perkiraan kasar komposisi gizi per 100 g (kkal, protein, karbohidrat, lemak) khas masakan Indonesia. Nilai ini hanya dipakai sebagai cadangan jika makanan tidak ada di database aplikasi.
Kembalikan hanya JSON sesuai skema: {"items":[{"name":"nama makanan","portion_g":150,"confidence":0.9,"estimate_kcal_100g":180,"estimate_protein_100g":5,"estimate_carb_100g":25,"estimate_fat_100g":7}]}.`;

export const RESPONSE_SCHEMA = {
  type: 'OBJECT',
  properties: {
    items: {
      type: 'ARRAY',
      items: {
        type: 'OBJECT',
        properties: {
          name: { type: 'STRING' },
          portion_g: { type: 'NUMBER' },
          confidence: { type: 'NUMBER' },
          estimate_kcal_100g: { type: 'NUMBER' },
          estimate_protein_100g: { type: 'NUMBER' },
          estimate_carb_100g: { type: 'NUMBER' },
          estimate_fat_100g: { type: 'NUMBER' },
        },
        required: [
          'name',
          'portion_g',
          'confidence',
          'estimate_kcal_100g',
          'estimate_protein_100g',
          'estimate_carb_100g',
          'estimate_fat_100g',
        ],
      },
    },
  },
  required: ['items'],
};

export interface NutritionEstimate {
  kcal_100g: number;
  protein_100g: number;
  carb_100g: number;
  fat_100g: number;
}

export interface CandidateItem {
  name: string;
  portion_g: number;
  confidence: number;
  estimate: NutritionEstimate | null;
}

type GeminiAttempt =
  | { kind: 'ok'; text: string }
  | { kind: 'retryable' }
  | { kind: 'fatal' }
  | { kind: 'timeout' };

export type GeminiOutcome =
  | { ok: true; text: string }
  | { ok: false; kind: 'timeout' | 'provider' };

export interface CallGeminiOptions {
  timeoutMs?: number;
}

export function toFiniteNumber(value: unknown): number | null {
  if (typeof value === 'number') return Number.isFinite(value) ? value : null;
  if (typeof value === 'string' && value.trim().length > 0) {
    const n = Number(value);
    return Number.isFinite(n) ? n : null;
  }
  return null;
}

/** Parses one per-100g estimate value; invalid/missing -> null, negatives -> 0. */
function parseEstimateValue(value: unknown): number | null {
  const parsed = toFiniteNumber(value);
  if (parsed === null) return null;
  return Math.max(0, parsed);
}

/**
 * Parses the model's per-100g fallback estimate. Missing/invalid individual
 * fields fall back to 0; when all four are missing/invalid the estimate is
 * null so the candidate stays a non-addable unmatched item.
 */
export function parseNutritionEstimate(
  record: Record<string, unknown>,
): NutritionEstimate | null {
  const kcal = parseEstimateValue(record.estimate_kcal_100g);
  const protein = parseEstimateValue(record.estimate_protein_100g);
  const carb = parseEstimateValue(record.estimate_carb_100g);
  const fat = parseEstimateValue(record.estimate_fat_100g);
  if (kcal === null && protein === null && carb === null && fat === null) {
    return null;
  }
  return {
    kcal_100g: kcal ?? 0,
    protein_100g: protein ?? 0,
    carb_100g: carb ?? 0,
    fat_100g: fat ?? 0,
  };
}

/** Pulls the text of the first candidate, concatenating non-thought parts. */
export function extractCandidateText(payload: unknown): string | null {
  if (!payload || typeof payload !== 'object') return null;
  const candidates = (payload as Record<string, unknown>).candidates;
  if (!Array.isArray(candidates) || candidates.length === 0) return null;
  const first = candidates[0];
  if (!first || typeof first !== 'object') return null;
  const content = (first as Record<string, unknown>).content;
  if (!content || typeof content !== 'object') return null;
  const parts = (content as Record<string, unknown>).parts;
  if (!Array.isArray(parts)) return null;

  const chunks: string[] = [];
  for (const part of parts) {
    if (!part || typeof part !== 'object') continue;
    const record = part as Record<string, unknown>;
    if (record.thought === true) continue;
    if (typeof record.text === 'string') chunks.push(record.text);
  }
  const text = chunks.join('').trim();
  return text.length > 0 ? text : null;
}

/**
 * Parses the model text into normalized candidates.
 * Returns null when the text is not usable JSON matching the schema shape;
 * returns [] for a valid empty result. Invalid entries are dropped, confidence
 * is clamped to 0..1, portion_g must be > 0, and at most 3 items are returned
 * ordered by confidence (descending).
 */
export function parseModelCandidates(text: string): CandidateItem[] | null {
  let cleaned = text.trim();
  // Strip a Markdown code fence if the model added one despite responseMimeType.
  const fenced = /^```(?:json)?\s*([\s\S]*?)\s*```$/i.exec(cleaned);
  if (fenced) cleaned = fenced[1].trim();

  let parsed: unknown;
  try {
    parsed = JSON.parse(cleaned);
  } catch {
    // Fallback: take the outermost JSON object if there is prose around it.
    const start = cleaned.indexOf('{');
    const end = cleaned.lastIndexOf('}');
    if (start === -1 || end <= start) return null;
    try {
      parsed = JSON.parse(cleaned.slice(start, end + 1));
    } catch {
      return null;
    }
  }

  let rawItems: unknown;
  if (Array.isArray(parsed)) {
    rawItems = parsed;
  } else if (parsed && typeof parsed === 'object') {
    rawItems = (parsed as Record<string, unknown>).items;
  }
  if (!Array.isArray(rawItems)) return null;

  const items: CandidateItem[] = [];
  for (const raw of rawItems) {
    if (!raw || typeof raw !== 'object') continue;
    const record = raw as Record<string, unknown>;
    if (typeof record.name !== 'string') continue;
    const name = record.name.trim();
    if (name.length === 0) continue;

    const portionG = toFiniteNumber(record.portion_g);
    if (portionG === null || portionG <= 0) continue;

    const confidenceRaw = toFiniteNumber(record.confidence);
    if (confidenceRaw === null) continue;
    const confidence = Math.min(1, Math.max(0, confidenceRaw));

    items.push({
      name: name.slice(0, 200),
      portion_g: portionG,
      confidence,
      estimate: parseNutritionEstimate(record),
    });
  }

  // Keep the most confident items first and cap at three.
  items.sort((a, b) => b.confidence - a.confidence);
  return items.slice(0, MAX_CANDIDATES);
}

async function callGeminiOnce(
  url: string,
  body: string,
  timeoutMs: number,
): Promise<GeminiAttempt> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  let rawText: string;
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body,
      signal: controller.signal,
    });
    if (response.status >= 500) {
      try {
        await response.body?.cancel();
      } catch {
        // Ignore body cancel errors.
      }
      return { kind: 'retryable' };
    }
    if (!response.ok) {
      try {
        await response.body?.cancel();
      } catch {
        // Ignore body cancel errors.
      }
      return { kind: 'fatal' };
    }
    rawText = await response.text();
  } catch {
    if (controller.signal.aborted) return { kind: 'timeout' };
    // Network error: safe to retry once.
    return { kind: 'retryable' };
  } finally {
    clearTimeout(timer);
  }

  let payload: unknown;
  try {
    payload = JSON.parse(rawText);
  } catch {
    return { kind: 'fatal' };
  }
  const text = extractCandidateText(payload);
  if (!text) return { kind: 'fatal' };
  return { kind: 'ok', text };
}

/**
 * Calls Gemini generateContent. One retry on 5xx or network errors.
 * Timeout aborts immediately (no retry) and resolves as kind 'timeout';
 * other provider failures resolve as kind 'provider'.
 */
export async function callGemini(
  url: string,
  body: string,
  options: CallGeminiOptions = {},
): Promise<GeminiOutcome> {
  const timeoutMs = options.timeoutMs ?? GEMINI_TIMEOUT_MS;

  const first = await callGeminiOnce(url, body, timeoutMs);
  if (first.kind === 'ok') return { ok: true, text: first.text };
  if (first.kind === 'timeout') return { ok: false, kind: 'timeout' };
  if (first.kind === 'fatal') return { ok: false, kind: 'provider' };

  // One retry on 5xx / network error. Never log the URL (it carries the key).
  console.warn('vision-estimate: Gemini attempt 1 failed, retrying once');
  const second = await callGeminiOnce(url, body, timeoutMs);
  if (second.kind === 'ok') return { ok: true, text: second.text };
  if (second.kind === 'timeout') return { ok: false, kind: 'timeout' };
  console.warn('vision-estimate: Gemini attempt 2 failed');
  return { ok: false, kind: 'provider' };
}
