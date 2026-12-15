import '../db/app_database.dart';

/// Wipes every local row that belongs to the signed-in user, in one
/// transaction.
///
/// Called when the auth session becomes `null` (sign-out) or switches to
/// another account, so the next user never sees the previous user's diary,
/// profile, outbox or pull cursors. Shared catalog data (`foods_global`,
/// `catalog_state`) and the `meta` key/value store (catalog version) are kept.
/// `entitlements` and `usage_daily` are user-scoped mirrors and are wiped too.
Future<void> clearLocalUserData(AppDatabase db) {
  return db.transaction(() async {
    await db.delete(db.profiles).go();
    await db.delete(db.foodsUser).go();
    await db.delete(db.entries).go();
    await db.delete(db.weightLogs).go();
    await db.delete(db.activities).go();
    await db.delete(db.favorites).go();
    await db.delete(db.entitlements).go();
    await db.delete(db.usageDaily).go();
    await db.delete(db.outbox).go();
    await db.delete(db.syncCursors).go();
  });
}
