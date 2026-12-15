import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalori/core/auth/auth_retry.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/ai_photo/ai_photo_models.dart';
import 'package:kalori/features/ai_photo/ai_photo_service.dart';

void main() {
  test('sends multipart image with auth headers and parses candidates', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'name': 'nasi putih',
              'portion_g': 150,
              'confidence': 0.92,
              'match': {
                'id': 'food-rice',
                'name': 'Nasi putih',
                'brand': null,
                'barcode': null,
                'kcal_100g': 130,
                'protein_100g': 2.7,
                'carb_100g': 28.2,
                'fat_100g': 0.3,
                'fiber_100g': null,
                'servings': [
                  {'label': 'centong', 'grams': 100},
                ],
                'category': null,
                'source': 'tkpi',
                'verified': true,
              },
            },
            {
              'name': 'ayam goreng',
              'portion_g': 90,
              'confidence': 0.78,
              'match': null,
              'estimate': {
                'kcal_100g': 250,
                'protein_100g': 18,
                'carb_100g': 5,
                'fat_100g': 16,
              },
            },
          ],
          'quota': {'limit': 5, 'used': 1, 'remaining': 4},
        }),
        200,
      );
    });

    final service = HttpVisionService(
      client: client,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => 'token-123',
    );
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
    final result = await service.estimate(jpegBytes: jpeg);

    expect(captured.method, 'POST');
    expect(
      captured.url.toString(),
      'https://example.supabase.co/functions/v1/vision-estimate',
    );
    expect(captured.headers['apikey'], 'pk-test');
    expect(captured.headers['Authorization'], 'Bearer token-123');
    expect(
      captured.headers['content-type'],
      startsWith('multipart/form-data; boundary='),
    );
    final body = String.fromCharCodes(captured.bodyBytes);
    expect(body, contains('name="image"'));
    expect(body, contains('filename="food.jpg"'));
    expect(captured.bodyBytes.length, greaterThan(jpeg.length));

    expect(result, isA<VisionEstimateSuccess>());
    final success = result as VisionEstimateSuccess;
    expect(success.quota!.remaining, 4);
    expect(success.candidates, hasLength(2));
    final first = success.candidates[0];
    expect(first.name, 'nasi putih');
    expect(first.portionG, 150);
    expect(first.confidence, closeTo(0.92, 0.0001));
    expect(first.match, isNotNull);
    expect(first.match!.id, 'food-rice');
    expect(first.match!.name, 'Nasi putih');
    expect(first.match!.kcal100g, 130);
    expect(first.match!.source, FoodSource.tkpi);
    expect(first.match!.servings.single.label, 'centong');
    expect(first.estimate, isNull);
    final second = success.candidates[1];
    expect(second.match, isNull);
    expect(second.estimate, isNotNull);
    expect(second.estimate!.kcal100g, 250);
    expect(second.estimate!.protein100g, 18);
    expect(second.estimate!.carb100g, 5);
    expect(second.estimate!.fat100g, 16);
    expect(second.isEstimated, isTrue);
    expect(second.canAdd, isTrue);
  });

  test('missing or invalid estimate parses as null', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'candidates': [
            {
              'name': 'tanpa estimasi',
              'portion_g': 100,
              'confidence': 0.7,
              'match': null,
            },
            {
              'name': 'estimasi null',
              'portion_g': 100,
              'confidence': 0.6,
              'match': null,
              'estimate': null,
            },
            {
              'name': 'estimasi invalid',
              'portion_g': 100,
              'confidence': 0.5,
              'match': null,
              'estimate': {
                'kcal_100g': 'x',
                'protein_100g': null,
                'carb_100g': '',
                'fat_100g': false,
              },
            },
          ],
        }),
        200,
      ),
    );
    final service = HttpVisionService(
      client: client,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => 'token',
    );
    final result = await service.estimate(
      jpegBytes: Uint8List.fromList([1, 2, 3]),
    );
    final success = result as VisionEstimateSuccess;
    expect(success.candidates, hasLength(3));
    for (final candidate in success.candidates) {
      expect(candidate.estimate, isNull);
      expect(candidate.isEstimated, isFalse);
      expect(candidate.canAdd, isFalse);
    }
  });

  test('maps HTTP status codes to typed results', () async {
    Future<VisionEstimateResult> respond(int status, String body) {
      final client = MockClient((_) async => http.Response(body, status));
      return HttpVisionService(
        client: client,
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => 'token',
      ).estimate(jpegBytes: Uint8List.fromList([1, 2, 3]));
    }

    expect(
      await respond(400, '{"error":"invalid_image"}'),
      isA<VisionInvalidImage>(),
    );
    expect(
      await respond(401, '{"error":"unauthorized"}'),
      isA<VisionUnauthorized>(),
    );
    final quota =
        await respond(
              429,
              '{"error":"quota_exhausted","quota":{"limit":5,"used":5,'
                  '"remaining":0}}',
            )
            as VisionQuotaExhausted;
    expect(quota.quota!.limit, 5);
    expect(quota.quota!.remaining, 0);
    expect(await respond(502, '{"error":"provider_error"}'), isA<VisionProviderError>());
    expect(await respond(503, '{"error":"ai_photo_disabled"}'), isA<VisionProviderError>());
    expect(await respond(504, '{"error":"provider_timeout"}'), isA<VisionProviderError>());
    expect(await respond(200, '{"candidates":"nope"}'), isA<VisionProviderError>());
  });

  test('network errors map to offline and timeouts to provider error', () async {
    final offlineClient = MockClient(
      (_) async => throw http.ClientException('offline'),
    );
    final offline = HttpVisionService(
      client: offlineClient,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => null,
    );
    expect(
      await offline.estimate(jpegBytes: Uint8List.fromList([1])),
      isA<VisionOffline>(),
    );

    final timeoutClient = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return http.Response('{}', 200);
    });
    final timedOut = HttpVisionService(
      client: timeoutClient,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => null,
      timeout: const Duration(milliseconds: 5),
    );
    expect(
      await timedOut.estimate(jpegBytes: Uint8List.fromList([1])),
      isA<VisionProviderError>(),
    );
  });

  group('401 recovery', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

    test('refreshes once and retries the multipart request', () async {
      var token = 'expired';
      final seenTokens = <String?>[];
      final client = MockClient((request) async {
        seenTokens.add(request.headers['Authorization']);
        if (request.headers['Authorization'] != 'Bearer fresh') {
          return http.Response('{"error":"unauthorized"}', 401);
        }
        return http.Response(
          jsonEncode({'candidates': <Object>[]}),
          200,
        );
      });
      var refreshes = 0;
      var signOuts = 0;

      final service = HttpVisionService(
        client: client,
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => token,
        authRecovery: AuthRecovery(
          refreshSession: () async {
            refreshes++;
            token = 'fresh';
            return true;
          },
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final result = await service.estimate(jpegBytes: jpeg);
      expect(result, isA<VisionEstimateSuccess>());
      expect(refreshes, 1);
      expect(signOuts, 0);
      expect(seenTokens, ['Bearer expired', 'Bearer fresh']);
    });

    test('refresh failure signs out and returns unauthorized', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{"error":"unauthorized"}', 401);
      });
      var signOuts = 0;

      final service = HttpVisionService(
        client: client,
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => 'token',
        authRecovery: AuthRecovery(
          refreshSession: () async => false,
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final result = await service.estimate(jpegBytes: jpeg);
      expect(result, isA<VisionUnauthorized>());
      expect(calls, 1);
      expect(signOuts, 1);
    });

    test('refresh that throws signs out and returns unauthorized', () async {
      var signOuts = 0;
      final service = HttpVisionService(
        client: MockClient(
          (_) async => http.Response('{"error":"unauthorized"}', 401),
        ),
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => 'token',
        authRecovery: AuthRecovery(
          refreshSession: () async => throw StateError('refresh failed'),
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final result = await service.estimate(jpegBytes: jpeg);
      expect(result, isA<VisionUnauthorized>());
      expect(signOuts, 1);
    });

    test('retry still returning 401 signs out and returns unauthorized', () async {
      var token = 'old';
      final seenTokens = <String?>[];
      final client = MockClient((request) async {
        seenTokens.add(request.headers['Authorization']);
        return http.Response('{"error":"unauthorized"}', 401);
      });
      var signOuts = 0;

      final service = HttpVisionService(
        client: client,
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => token,
        authRecovery: AuthRecovery(
          refreshSession: () async {
            token = 'new';
            return true;
          },
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final result = await service.estimate(jpegBytes: jpeg);
      expect(result, isA<VisionUnauthorized>());
      expect(signOuts, 1);
      expect(seenTokens, ['Bearer old', 'Bearer new']);
    });
  });
}
