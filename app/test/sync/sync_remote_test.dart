import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/remote_mappers.dart';
import 'package:kalori/core/sync/sync_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('error classification', () {
    test('HTTP 5xx, 408 and 429 are retryable; other 4xx are permanent', () {
      for (final status in ['500', '502', '503', '504', '408', '429']) {
        final failure = toSyncRemoteException(
          PostgrestException(message: 'upstream', code: status),
        );
        expect(failure.retryable, isTrue, reason: 'HTTP $status');
        expect(failure.statusCode, int.parse(status));
      }

      for (final status in ['400', '401', '403', '404', '409', '422']) {
        final failure = toSyncRemoteException(
          PostgrestException(message: 'rejected', code: status),
        );
        expect(failure.retryable, isFalse, reason: 'HTTP $status');
        expect(failure.statusCode, int.parse(status));
        expect(
          failure.authFailure,
          status == '401',
          reason: 'HTTP $status',
        );
      }
    });

    test('Postgres SQLSTATE and PostgREST codes are classified', () {
      const retryableCodes = [
        '08006',
        '40001',
        '40P01',
        '53300',
        '57014',
        'XX000',
        'PGRST000',
        'PGRST003',
      ];
      for (final code in retryableCodes) {
        final failure = toSyncRemoteException(
          PostgrestException(message: 'transient', code: code),
        );
        expect(failure.retryable, isTrue, reason: code);
        expect(failure.code, code);
        expect(failure.authFailure, isFalse, reason: code);
      }

      const permanentCodes = [
        '23505',
        '23514',
        '42501',
        '22P02',
        'PGRST301',
        'PGRST303',
        'PGRST204',
      ];
      for (final code in permanentCodes) {
        final failure = toSyncRemoteException(
          PostgrestException(message: 'constraint', code: code),
        );
        expect(failure.retryable, isFalse, reason: code);
        expect(failure.code, code);
        // JWT errors (PGRST301/PGRST303) are auth failures, not permanent 4xx.
        expect(
          failure.authFailure,
          code == 'PGRST301' || code == 'PGRST303',
          reason: code,
        );
      }

      final duplicate = toSyncRemoteException(
        const PostgrestException(message: 'duplicate key value', code: '23505'),
      );
      expect(duplicate.statusCode, 409);

      final rls = toSyncRemoteException(
        const PostgrestException(message: 'permission denied', code: '42501'),
      );
      expect(rls.statusCode, 403);
    });

    test('PostgrestException without a code falls back to transport hints', () {
      expect(
        toSyncRemoteException(
          const PostgrestException(message: 'connection refused'),
        ).retryable,
        isTrue,
      );
    });

    test('auth errors, timeouts, transport errors and bad payloads', () {
      expect(
        toSyncRemoteException(
          AuthRetryableFetchException(message: 'socket closed'),
        ).retryable,
        isTrue,
      );
      final unauthorized = toSyncRemoteException(
        const AuthException('unauthorized', statusCode: '401'),
      );
      expect(unauthorized.retryable, isFalse);
      expect(unauthorized.authFailure, isTrue);
      expect(unauthorized.statusCode, 401);

      final unavailable = toSyncRemoteException(
        const AuthException('unavailable', statusCode: '503'),
      );
      expect(unavailable.retryable, isTrue);
      expect(unavailable.authFailure, isFalse);

      final noStatus = toSyncRemoteException(
        const AuthException('no status'),
      );
      expect(noStatus.retryable, isFalse);
      expect(noStatus.authFailure, isFalse);

      expect(toSyncRemoteException(TimeoutException('slow')).retryable, isTrue);
      expect(
        toSyncRemoteException(Exception('Failed host lookup')).retryable,
        isTrue,
      );
      expect(
        toSyncRemoteException(const FormatException('bad json')).retryable,
        isFalse,
      );
      expect(toSyncRemoteException(TypeError()).retryable, isFalse);

      const passthrough = SyncRemoteException(
        'offline',
        retryable: true,
        statusCode: 503,
      );
      expect(
        identical(toSyncRemoteException(passthrough), passthrough),
        isTrue,
      );
    });

    test('SyncRemoteException exposes its fields', () {
      const failure = SyncRemoteException(
        'bad request',
        retryable: false,
        statusCode: 400,
        code: '23514',
      );
      expect(failure.message, 'bad request');
      expect(failure.retryable, isFalse);
      expect(failure.statusCode, 400);
      expect(failure.code, '23514');
      expect(failure.authFailure, isFalse);
      expect(failure.toString(), contains('bad request'));

      const authFailure = SyncRemoteException(
        'JWT expired',
        retryable: false,
        statusCode: 401,
        code: 'PGRST301',
        authFailure: true,
      );
      expect(authFailure.authFailure, isTrue);
      expect(authFailure.toString(), contains('authFailure: true'));
    });
  });

  group('timestamp helpers', () {
    test('parses PostgREST timestamptz strings into UTC', () {
      final parsed = parseTimestamp('2026-12-14T10:20:30.123456+00:00', 'test');
      expect(parsed.isUtc, isTrue);
      expect(parsed, DateTime.utc(2026, 12, 14, 10, 20, 30, 123, 456));

      final offset = parseTimestamp('2026-12-14T17:20:30+07:00', 'test');
      expect(offset, DateTime.utc(2026, 12, 14, 10, 20, 30));
    });

    test('formats DateTime as UTC ISO strings', () {
      final local = DateTime(2026, 12, 14, 17, 20, 30);
      final formatted = formatTimestamp(local);
      expect(formatted, endsWith('Z'));
      expect(DateTime.parse(formatted).isAtSameMomentAs(local.toUtc()), isTrue);
      expect(formatTimestampOrNull(null), isNull);
      expect(parseTimestampOrNull(null, 'test'), isNull);
    });

    test('rejects invalid timestamps', () {
      expect(() => parseTimestamp('not a date', 'test'), throwsFormatException);
      expect(() => parseTimestamp(null, 'test'), throwsFormatException);
    });
  });

  group('remote to companion mappers', () {
    test('entry handles ints, nulls, enums and UTC timestamps', () {
      final companion = entryCompanionFromRemote({
        'id': 'entry-1',
        'user_id': 'user-1',
        'food_type': 'user',
        'food_id': null,
        'name_snapshot': 'Sambal',
        'kcal': 130,
        'protein': 2,
        'carb': 28,
        'fat': 0,
        'qty_g': 150,
        'portion_label': null,
        'meal': 'breakfast',
        'logged_date': '2026-12-14',
        'source': 'ai',
        'ai_confidence': 0.92,
        'client_created_at': null,
        'created_at': '2026-12-14T10:00:00+00:00',
        'updated_at': '2026-12-14T17:00:01.5+07:00',
        'deleted_at': null,
      });

      expect(companion.id.value, 'entry-1');
      expect(companion.userId.value, 'user-1');
      expect(companion.foodType.value, FoodType.user);
      expect(companion.foodId.value, isNull);
      expect(companion.kcal.value, 130.0);
      expect(companion.protein.value, 2.0);
      expect(companion.carb.value, 28.0);
      expect(companion.fat.value, 0.0);
      expect(companion.qtyG.value, 150.0);
      expect(companion.meal.value, Meal.breakfast);
      expect(companion.loggedDate.value, '2026-12-14');
      expect(companion.source.value, EntrySource.ai);
      expect(companion.aiConfidence.value, 0.92);
      expect(companion.deletedAt.value, isNull);
      expect(companion.createdAt.value, DateTime.utc(2026, 12, 14, 10));
      expect(
        companion.updatedAt.value,
        DateTime.utc(2026, 12, 14, 10, 0, 1, 500),
      );
    });

    test('foods_user encodes servings jsonb into local TEXT', () {
      final companion = foodUserCompanionFromRemote({
        'id': 'food-1',
        'user_id': 'user-1',
        'name': 'Sambal',
        'barcode': null,
        'kcal_100g': 90.5,
        'protein_100g': 2,
        'carb_100g': 12.5,
        'fat_100g': 3.25,
        'fiber_100g': null,
        'servings': [
          {'label': 'sdm', 'grams': 15},
        ],
        'created_at': '2026-12-14T10:00:00+00:00',
        'updated_at': '2026-12-14T10:00:00+00:00',
        'deleted_at': null,
      });

      expect(companion.name.value, 'Sambal');
      expect(companion.barcode.value, isNull);
      expect(companion.kcal_100g.value, 90.5);
      expect(companion.protein_100g.value, 2.0);
      expect(companion.fiber_100g.value, isNull);
      expect(companion.servings.value, '[{"label":"sdm","grams":15}]');
      expect(companion.deletedAt.value, isNull);
    });

    test('weight, entitlement, favorite and profile companions', () {
      final weight = weightLogCompanionFromRemote({
        'id': 'w-1',
        'user_id': 'user-1',
        'weight_kg': 70,
        'logged_date': '2026-12-14',
        'created_at': '2026-12-14T10:00:00+00:00',
        'updated_at': '2026-12-14T10:00:00+00:00',
        'deleted_at': null,
      });
      expect(weight.weightKg.value, 70.0);
      expect(weight.loggedDate.value, '2026-12-14');

      final entitlement = entitlementCompanionFromRemote({
        'user_id': 'user-1',
        'tier': 'pro',
        'expires_at': null,
        'provider': null,
        'created_at': '2026-12-14T10:00:00+00:00',
        'updated_at': '2026-12-14T10:00:00+00:00',
      });
      expect(entitlement.userId.value, 'user-1');
      expect(entitlement.tier.value, EntitlementTier.pro);
      expect(entitlement.expiresAt.value, isNull);
      expect(entitlement.provider.value, isNull);

      final favorite = favoriteCompanionFromRemote({
        'user_id': 'user-1',
        'food_type': 'global',
        'food_id': 'food-1',
        'created_at': '2026-12-14T10:00:00+00:00',
      });
      expect(favorite.userId.value, 'user-1');
      expect(favorite.foodType.value, FoodType.global);
      expect(favorite.foodId.value, 'food-1');

      final profile = profileCompanionFromRemote({
        'id': 'user-1',
        'sex': 'female',
        'birth_date': '1995-05-05',
        'height_cm': 160,
        'activity_level': 'very_active',
        'goal_type': 'maintain',
        'goal_rate_kg_week': 1,
        'target_kcal': 1900,
        'protein_g': 100,
        'carb_g': 200,
        'fat_g': 60,
        'locale': 'id-ID',
        'created_at': '2026-12-14T10:00:00+00:00',
        'updated_at': '2026-12-14T10:00:00+00:00',
        'deleted_at': null,
      });
      expect(profile.sex.value, Sex.female);
      expect(profile.activityLevel.value, ActivityLevel.very_active);
      expect(profile.goalType.value, GoalType.maintain);
      expect(profile.goalRateKgWeek.value, 1.0);
      expect(profile.targetKcal.value, 1900);
    });

    test('malformed remote rows throw FormatException', () {
      expect(
        () => favoriteCompanionFromRemote({
          'user_id': 'user-1',
          'food_type': 'unknown',
          'food_id': 'food-1',
          'created_at': '2026-12-14T10:00:00+00:00',
        }),
        throwsFormatException,
      );
      expect(
        () => weightLogCompanionFromRemote({'id': 'w-1'}),
        throwsFormatException,
      );
    });

    test('servings helpers tolerate missing or corrupt values', () {
      expect(decodeServingsForRemote('[{"label":"piring","grams":200}]'), [
        {'label': 'piring', 'grams': 200},
      ]);
      expect(decodeServingsForRemote('not json'), isEmpty);
      expect(decodeServingsForRemote('{"a":1}'), isEmpty);
      expect(encodeServingsFromRemote(null, 'test'), '[]');
      expect(
        encodeServingsFromRemote([
          {'label': 'gelas', 'grams': 250},
        ], 'test'),
        '[{"label":"gelas","grams":250}]',
      );
      expect(encodeServingsFromRemote('[]', 'test'), '[]');
    });
  });
}
