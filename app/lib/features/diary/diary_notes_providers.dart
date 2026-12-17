import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';
import '../water/water_providers.dart';

const int maxDiaryNoteLength = 280;

/// User-scoped meta key for a daily diary note (cleared on sign-out via the
/// `user:` prefix in `clearLocalUserData`).
String diaryNoteMetaKey(String userId, String day) => 'user:$userId:note:$day';

/// Reactive daily note for one `yyyy-MM-dd` calendar day, or `null` when empty.
final diaryNoteProvider = FutureProvider.autoDispose.family<String?, String>((
  ref,
  day,
) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;

  ref.watch(metaTableUpdatesProvider);
  final db = ref.watch(appDatabaseProvider);
  final raw = await db.syncDao.getMeta(diaryNoteMetaKey(userId, day));
  final trimmed = raw?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
});

/// Local persistence for daily diary notes.
class DiaryNoteRepository {
  const DiaryNoteRepository(this._db);

  final AppDatabase _db;

  Future<void> saveNote({
    required String userId,
    required String day,
    required String text,
  }) {
    final trimmed = text.trim();
    final key = diaryNoteMetaKey(userId, day);
    if (trimmed.isEmpty) {
      return _db.syncDao.removeMeta(key);
    }
    final capped = trimmed.length > maxDiaryNoteLength
        ? trimmed.substring(0, maxDiaryNoteLength)
        : trimmed;
    return _db.syncDao.setMeta(key, capped);
  }

  Future<void> clearNote({required String userId, required String day}) {
    return _db.syncDao.removeMeta(diaryNoteMetaKey(userId, day));
  }
}

final diaryNoteRepositoryProvider = Provider<DiaryNoteRepository>((ref) {
  return DiaryNoteRepository(ref.watch(appDatabaseProvider));
});
