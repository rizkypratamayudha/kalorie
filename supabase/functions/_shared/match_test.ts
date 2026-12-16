import { assertAlmostEquals, assertEquals } from 'jsr:@std/assert@1';
import {
  diceBigramSimilarity,
  escapeLikePattern,
  isAcceptableNameMatch,
  MATCH_THRESHOLD,
  normalizeName,
  searchTokens,
} from './match.ts';

Deno.test('normalizeName lowercases, strips diacritics and collapses punctuation', () => {
  assertEquals(normalizeName('  Nasi   GORENG  '), 'nasi goreng');
  assertEquals(normalizeName('Café au lait!'), 'cafe au lait');
  assertEquals(normalizeName('ayam-geprek!!'), 'ayam geprek');
  assertEquals(normalizeName('   '), '');
});

Deno.test('escapeLikePattern escapes backslash, percent and underscore', () => {
  assertEquals(escapeLikePattern('100%_a\\b'), '100\\%\\_a\\\\b');
  assertEquals(escapeLikePattern('nasi goreng'), 'nasi goreng');
});

Deno.test('searchTokens returns up to three distinct tokens, longest first', () => {
  assertEquals(searchTokens('Nasi goreng kampung'), ['kampung', 'goreng', 'nasi']);
  assertEquals(searchTokens('nasi nasi NASI goreng'), ['goreng', 'nasi']);
  assertEquals(searchTokens('  !!  '), []);
  assertEquals(searchTokens('satu dua tiga empat', 2), ['empat', 'satu']);
});

Deno.test('diceBigramSimilarity scores normalized Indonesian dish names', () => {
  assertEquals(diceBigramSimilarity('Nasi Goreng', 'nasi   goreng!!'), 1);
  assertEquals(diceBigramSimilarity('nasi putih', 'ayam goreng'), 0);
  assertEquals(diceBigramSimilarity('', 'nasi'), 0);
  assertEquals(diceBigramSimilarity('a', 'A'), 1);
  assertEquals(diceBigramSimilarity('a', 'b'), 0);

  // "nasi goreng" (10 bigrams) vs "nasi goreng spesial" (18 bigrams): 10 shared.
  assertAlmostEquals(diceBigramSimilarity('nasi goreng', 'Nasi goreng spesial'), 20 / 28, 1e-9);
  // A modifier word must not prevent matching the base dish.
  assertAlmostEquals(diceBigramSimilarity('nasi goreng kampung', 'Nasi goreng'), 20 / 28, 1e-9);
  assertAlmostEquals(MATCH_THRESHOLD, 0.78, 1e-9);
});

Deno.test('isAcceptableNameMatch accepts modifier variants and spelling variants', () => {
  assertEquals(isAcceptableNameMatch('nasi goreng kampung', 'Nasi goreng'), true);
  assertEquals(isAcceptableNameMatch('nasi putih', 'Nasi putih (beras)'), true);
  assertEquals(isAcceptableNameMatch('mie goreng', 'Mi goreng'), true);
  assertEquals(isAcceptableNameMatch('Nasi Goreng', 'nasi   goreng!!'), true);
  assertEquals(isAcceptableNameMatch('', 'nasi'), false);
});

Deno.test('isAcceptableNameMatch rejects similar but different dishes', () => {
  assertEquals(isAcceptableNameMatch('ayam geprek', 'Ayam goreng'), false);
  assertEquals(isAcceptableNameMatch('nasi putih', 'nasi merah'), false);
  assertEquals(isAcceptableNameMatch('ikan bakar', 'ikan goreng'), false);
});
