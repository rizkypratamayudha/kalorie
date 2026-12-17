import 'dart:math' as math;

/// Indonesian culinary synonym, spelling-variant, multi-token, and bounded
/// typo-tolerant search matcher + relevance scorer for the local food catalog.
///
/// Designed for ~1,000–5,000 rows in memory: runs in a few milliseconds,
/// completely offline, with zero external dependencies.
abstract final class FoodSearchMatcher {
  /// Multi-word phrase aliases normalized before tokenizing.
  static const Map<String, List<String>> _phraseAliases = <String, List<String>>{
    'nasi putih': ['nasi'],
    'nasi merah': ['nasi beras merah', 'beras merah'],
    'roti tawar': ['roti putih'],
    'mi instan': ['mie instan', 'mi kering', 'bihun goreng instan'],
    'mie instan': ['mi instan', 'mi kering', 'bihun goreng instan'],
    'telor dadar': ['telur dadar'],
    'telor ceplok': ['telur mata sapi', 'telur'],
    'telur ceplok': ['telur mata sapi', 'telur'],
    'telor rebus': ['telur rebus', 'telur'],
    'telor asin': ['telur bebek, asin', 'telur asin'],
    'telur asin': ['telur bebek, asin', 'telur'],
    'dada ayam': ['ayam, daging', 'ayam'],
    'paha ayam': ['ayam, daging', 'ayam'],
    'es teh': ['teh'],
    'air kelapa': ['kelapa muda, air'],
    'ubi kayu': ['singkong'],
    'ketela pohon': ['singkong'],
    'terang bulan': ['martabak'],
    'kacang tanah': ['kacang'],
  };

  /// Single-token Indonesian spelling variants & common synonyms.
  static const Map<String, List<String>> _tokenSynonyms = <String, List<String>>{
    'telor': ['telur'],
    'telur': ['telor'],
    'mi': ['mie'],
    'mie': ['mi'],
    'bakmie': ['bakmi', 'mie'],
    'bakmi': ['bakmie', 'mie'],
    'kwetiaw': ['kwetiau'],
    'kwetiau': ['kwetiaw'],
    'krupuk': ['kerupuk'],
    'kerupuk': ['krupuk'],
    'saos': ['saus'],
    'saus': ['saos'],
    'cabe': ['cabai'],
    'cabai': ['cabe'],
    'duren': ['durian'],
    'durian': ['duren'],
    'kangkong': ['kangkung'],
    'kol': ['kubis'],
    'kubis': ['kol'],
    'singkong': ['ubi', 'ketela'],
    'alpuket': ['alpukat'],
    'apukat': ['alpukat'],
    'pokat': ['alpukat'],
    'kedelai': ['kedele'],
    'kedele': ['kedelai'],
    'keju': ['cheese'],
    'susu': ['milk'],
    'kopi': ['coffee'],
    'teh': ['tea'],
    'ayam': ['chicken'],
    'ikan': ['fish'],
    'sapi': ['beef', 'daging'],
    'kentang': ['potato'],
    'pisang': ['banana'],
    'apel': ['apple'],
    'jeruk': ['orange'],
    'mangga': ['mango'],
    'semangka': ['watermelon', 'water melon'],
    'pepaya': ['papaya'],
    'jambu': ['guava'],
    'ceplok': ['mata sapi'],
    'gorengan': ['goreng'],
    'sayur': ['sayuran', 'sop', 'tumis'],
  };

  static final RegExp _separator = RegExp(r'[^a-z0-9]+');

  /// Lowercases, trims, and collapses whitespace/punctuation.
  static String normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(_separator, ' ')
        .trim();
  }

  /// Splits [input] into non-empty normalized tokens.
  static List<String> tokenize(String input) {
    final norm = normalize(input);
    if (norm.isEmpty) return const <String>[];
    return norm.split(' ');
  }

  /// Returns candidate normalized queries to evaluate: the original normalized
  /// query plus any phrase alias expansions.
  static List<String> expandQuery(String rawQuery) {
    final norm = normalize(rawQuery);
    if (norm.isEmpty) return const <String>[];
    final variants = <String>[norm];
    final aliasTargets = _phraseAliases[norm];
    if (aliasTargets != null) {
      for (final target in aliasTargets) {
        final t = normalize(target);
        if (t.isNotEmpty && !variants.contains(t)) {
          variants.add(t);
        }
      }
    }
    return variants;
  }

  /// Scores how well [foodName] matches [rawQuery].
  ///
  /// Returns `0` when [foodName] does not match. Higher scores rank higher:
  /// * `1000`: exact normalized match
  /// * `850`: food name starts with query
  /// * `700`: exact substring match
  /// * `560`: all tokens match (exact or prefix, any word order)
  /// * `440`: matches via Indonesian synonym / phrase alias
  /// * `300`: bounded typo-tolerant fuzzy match
  static int score(String rawQuery, String foodName) {
    final rawNorm = normalize(rawQuery);
    final nameNorm = normalize(foodName);
    if (rawNorm.isEmpty || nameNorm.isEmpty) return 0;

    final nameTokens = nameNorm.split(' ');
    final direct = _scoreDirect(rawNorm, nameNorm, nameTokens);
    if (direct >= 560) {
      // Slightly prefer shorter, cleaner food names on equal match tier.
      return direct + _lengthBonus(nameNorm.length);
    }

    var best = direct;

    // Try phrase alias expansions (e.g. "nasi putih" -> "nasi", "roti tawar" -> "roti putih").
    final variants = expandQuery(rawQuery);
    for (var i = 1; i < variants.length; i++) {
      final aliasScore = _scoreDirect(variants[i], nameNorm, nameTokens);
      if (aliasScore > 0) {
        final mapped = aliasScore >= 850 ? 520 : 440;
        if (mapped > best) best = mapped;
      }
    }

    // Try token-level synonym + fuzzy matching.
    final queryTokens = rawNorm.split(' ');
    if (queryTokens.isNotEmpty) {
      final tokenScore = _scoreTokensWithSynonymsAndTypos(
        queryTokens,
        nameNorm,
        nameTokens,
      );
      if (tokenScore > best) best = tokenScore;
    }

    if (best <= 0) return 0;
    return best + _lengthBonus(nameNorm.length);
  }

  static int _scoreDirect(
    String queryNorm,
    String nameNorm,
    List<String> nameTokens,
  ) {
    if (nameNorm == queryNorm) return 1000;
    if (nameNorm.startsWith('$queryNorm ') || nameNorm.startsWith(queryNorm)) {
      return 850;
    }
    if (nameNorm.contains(queryNorm)) return 700;

    final queryTokens = queryNorm.split(' ');
    if (queryTokens.length >= 2) {
      final allFound = queryTokens.every(
        (qt) => nameTokens.any((nt) => nt == qt || nt.startsWith(qt)),
      );
      if (allFound) return 560;
    }
    return 0;
  }

  static int _scoreTokensWithSynonymsAndTypos(
    List<String> queryTokens,
    String nameNorm,
    List<String> nameTokens,
  ) {
    var usedSynonym = false;
    var usedFuzzy = false;

    for (final qt in queryTokens) {
      // 1. Direct exact/prefix/contains match on a name token.
      final directHit = nameTokens.any(
        (nt) => nt == qt || nt.startsWith(qt) || (qt.length >= 4 && nt.contains(qt)),
      );
      if (directHit) continue;

      // 2. Synonym expansion for this token.
      final syns = _tokenSynonyms[qt];
      if (syns != null) {
        final synHit = syns.any(
          (syn) =>
              nameNorm.contains(syn) ||
              nameTokens.any((nt) => nt == syn || nt.startsWith(syn)),
        );
        if (synHit) {
          usedSynonym = true;
          continue;
        }
      }

      // 3. Bounded typo match (Damerau-Levenshtein <= 1 for len >= 5, <= 2 for
      // len >= 8). Require the same starting letter so distinct short words
      // like "bayam" (spinach) never fuzzy-match "ayam" (chicken).
      final maxDist = qt.length >= 8 ? 2 : (qt.length >= 5 ? 1 : 0);
      if (maxDist > 0) {
        final fuzzyHit = nameTokens.any(
          (nt) =>
              nt.isNotEmpty &&
              nt.codeUnitAt(0) == qt.codeUnitAt(0) &&
              (nt.length - qt.length).abs() <= maxDist &&
              damerauLevenshtein(qt, nt) <= maxDist,
        );
        if (fuzzyHit) {
          usedFuzzy = true;
          continue;
        }
      }

      return 0;
    }

    if (usedFuzzy) return 300;
    if (usedSynonym) return 440;
    return 560;
  }

  static int _lengthBonus(int length) => math.max(0, 40 - length ~/ 2);

  /// Optimal string alignment (Damerau-Levenshtein) edit distance where
  /// adjacent character transpositions (e.g. `gorneg` -> `goreng`) count as 1.
  static int damerauLevenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final rows = a.length + 1;
    final cols = b.length + 1;
    final d = List<List<int>>.generate(
      rows,
      (i) => List<int>.filled(cols, 0),
    );
    for (var i = 0; i < rows; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j < cols; j++) {
      d[0][j] = j;
    }

    for (var i = 1; i < rows; i++) {
      final ca = a.codeUnitAt(i - 1);
      for (var j = 1; j < cols; j++) {
        final cb = b.codeUnitAt(j - 1);
        final cost = ca == cb ? 0 : 1;
        var best = math.min(
          math.min(d[i - 1][j] + 1, d[i][j - 1] + 1),
          d[i - 1][j - 1] + cost,
        );
        if (i > 1 &&
            j > 1 &&
            ca == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == cb) {
          best = math.min(best, d[i - 2][j - 2] + 1);
        }
        d[i][j] = best;
      }
    }
    return d[a.length][b.length];
  }
}
