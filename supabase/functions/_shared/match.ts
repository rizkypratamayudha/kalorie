// Fuzzy name matching against `foods_global` for AI photo candidates.
//
// Strategy (per tech-stack.md §8):
//   1. Case-insensitive exact name match.
//   2. Otherwise fetch up to 50 candidate rows whose name ilike one of the
//      candidate's tokens (longest tokens first, wildcards escaped) and score
//      them in TypeScript.
//
// Similarity metric: Sørensen–Dice coefficient over the multiset of character
// bigrams of the normalized name (lowercase, diacritics stripped, punctuation
// and repeated whitespace collapsed). 1.0 = identical normalized strings,
// 0 = no shared bigrams. Fuzzy matches are additionally gated by
// isAcceptableNameMatch (token containment or a strong Dice score >= 0.78).

import type { SupabaseClient } from 'jsr:@supabase/supabase-js@2';
import { FOOD_COLUMNS, toFoodRow, type FoodRow } from './foods.ts';

export const MATCH_THRESHOLD = 0.78;
export const MAX_FUZZY_CANDIDATES = 120;

export function normalizeName(name: string): string {
  return name
    .normalize('NFKD')
    .replace(/\p{M}+/gu, '')
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();
}

/** Escapes LIKE/ILIKE wildcards so user/model text matches literally. */
export function escapeLikePattern(value: string): string {
  return value.replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
}

function bigramCounts(value: string): Map<string, number> {
  const counts = new Map<string, number>();
  for (let i = 0; i < value.length - 1; i++) {
    const gram = value.slice(i, i + 2);
    counts.set(gram, (counts.get(gram) ?? 0) + 1);
  }
  return counts;
}

export function diceBigramSimilarity(a: string, b: string): number {
  const na = normalizeName(a);
  const nb = normalizeName(b);
  if (na.length === 0 || nb.length === 0) return 0;
  if (na === nb) return 1;
  if (na.length < 2 || nb.length < 2) return 0;

  const aCounts = bigramCounts(na);
  const bCounts = bigramCounts(nb);
  let aTotal = 0;
  let bTotal = 0;
  let overlap = 0;
  for (const count of aCounts.values()) aTotal += count;
  for (const count of bCounts.values()) bTotal += count;
  for (const [gram, aCount] of aCounts) {
    overlap += Math.min(aCount, bCounts.get(gram) ?? 0);
  }
  return (2 * overlap) / (aTotal + bTotal);
}

/**
 * Whether a fuzzy database name is a trustworthy match for [query].
 *
 * * Identical normalized names always match.
 * * Token containment matches base dishes with extra modifiers
 *   ("nasi goreng kampung" <-> "nasi goreng") and parenthetical variants.
 * * Otherwise require a strong bigram Dice score (small spelling variants).
 *   This rejects different dishes that merely share a word, e.g.
 *   "ayam geprek" vs "ayam goreng".
 */
export function isAcceptableNameMatch(query: string, candidate: string): boolean {
  const q = normalizeName(query);
  const c = normalizeName(candidate);
  if (q.length === 0 || c.length === 0) return false;
  if (q === c) return true;

  const qTokens = new Set(q.split(' '));
  const cTokens = new Set(c.split(' '));
  const qContained = [...qTokens].every((token) => cTokens.has(token));
  const cContained = [...cTokens].every((token) => qTokens.has(token));
  if (qContained || cContained) return true;

  return diceBigramSimilarity(query, candidate) >= MATCH_THRESHOLD;
}

/**
 * Distinct alphanumeric tokens of the normalized name, longest first (first
 * occurrence wins on ties). Used as ILIKE probe terms for fuzzy candidates.
 */
export function searchTokens(name: string, maxTokens = 3): string[] {
  const seen = new Set<string>();
  const tokens: string[] = [];
  for (const token of normalizeName(name).split(' ')) {
    if (token.length === 0 || seen.has(token)) continue;
    seen.add(token);
    tokens.push(token);
  }
  tokens.sort((a, b) => b.length - a.length);
  return tokens.slice(0, maxTokens);
}

export async function findFoodMatch(
  serviceClient: SupabaseClient,
  rawName: string,
): Promise<FoodRow | null> {
  const name = rawName.trim();
  if (name.length === 0) return null;

  try {
    // 1. Case-insensitive exact match (wildcards escaped so % and _ are literal).
    const { data: exactRows, error: exactError } = await serviceClient
      .from('foods_global')
      .select(FOOD_COLUMNS)
      .is('deleted_at', null)
      .ilike('name', escapeLikePattern(name))
      .order('created_at', { ascending: true })
      .limit(1);
    if (exactError) {
      console.error('match: exact name lookup failed');
      return null;
    }
    if (Array.isArray(exactRows) && exactRows.length > 0) {
      return toFoodRow(exactRows[0] as Record<string, unknown>);
    }

    // 2. Fuzzy candidates: probe with up to 3 tokens (longest first), keeping
    //    at most MAX_FUZZY_CANDIDATES unique rows in total, then score them.
    const tokens = searchTokens(name);
    if (tokens.length === 0) return null;

    const candidates: Array<Record<string, unknown>> = [];
    const seenIds = new Set<string>();
    for (const token of tokens) {
      const remaining = MAX_FUZZY_CANDIDATES - candidates.length;
      if (remaining <= 0) break;
      const { data: fuzzyRows, error: fuzzyError } = await serviceClient
        .from('foods_global')
        .select(FOOD_COLUMNS)
        .is('deleted_at', null)
        .ilike('name', `%${escapeLikePattern(token)}%`)
        .limit(remaining);
      if (fuzzyError) {
        console.error('match: candidate lookup failed');
        return null;
      }
      for (const row of (fuzzyRows ?? []) as Array<Record<string, unknown>>) {
        if (!row || typeof row.name !== 'string') continue;
        const id = String(row.id);
        if (seenIds.has(id)) continue;
        seenIds.add(id);
        candidates.push(row);
        if (candidates.length >= MAX_FUZZY_CANDIDATES) break;
      }
    }

    let bestRow: Record<string, unknown> | null = null;
    let bestScore = -1;
    for (const row of candidates) {
      const candidateName = row.name as string;
      if (!isAcceptableNameMatch(name, candidateName)) continue;
      const score = diceBigramSimilarity(name, candidateName);
      if (score > bestScore) {
        bestScore = score;
        bestRow = row;
      }
    }
    if (!bestRow) return null;
    return toFoodRow(bestRow);
  } catch {
    console.error('match: food lookup threw');
    return null;
  }
}
