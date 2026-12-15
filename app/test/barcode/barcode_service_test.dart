import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalori/core/auth/auth_retry.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/barcode/barcode_models.dart';
import 'package:kalori/features/barcode/barcode_service.dart';

void main() {
  test('posts the barcode with auth headers and parses a food row', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'found': true,
          'source': 'off',
          'food': {
            'id': 'food-1',
            'name': 'Susu UHT',
            'brand': 'Indomilk',
            'barcode': '8991234567890',
            'kcal_100g': 120,
            'protein_100g': 5,
            'carb_100g': 10,
            'fat_100g': 6,
            'fiber_100g': 0.5,
            'servings': [
              {'label': 'gelas', 'grams': 250},
            ],
            'category': 'minuman',
            'source': 'off',
            'verified': false,
          },
        }),
        200,
      );
    });

    final service = HttpBarcodeService(
      client: client,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => 'token-123',
    );
    final result = await service.lookup('5449000000996');

    expect(captured.method, 'POST');
    expect(
      captured.url.toString(),
      'https://example.supabase.co/functions/v1/barcode-lookup',
    );
    expect(captured.headers['apikey'], 'pk-test');
    expect(captured.headers['Authorization'], 'Bearer token-123');
    expect(captured.headers['Content-Type'], 'application/json');
    expect(jsonDecode(captured.body), {'barcode': '5449000000996'});

    expect(result, isA<BarcodeFound>());
    final found = result as BarcodeFound;
    expect(found.source, 'off');
    expect(found.food.id, 'food-1');
    expect(found.food.name, 'Susu UHT');
    expect(found.food.brand, 'Indomilk');
    expect(found.food.kcal100g, 120);
    expect(found.food.protein100g, 5);
    expect(found.food.fiber100g, 0.5);
    expect(found.food.source, FoodSource.off);
    expect(found.food.servings, hasLength(1));
    expect(found.food.servings.single.label, 'gelas');
    expect(found.food.servings.single.grams, 250);
  });

  test('parses https image_url and mirrors it on companion and FoodItem', () {
    final withImage = BarcodeFood.fromJson({
      'id': 'food-1',
      'name': 'Susu UHT',
      'kcal_100g': 120,
      'category': 'minuman',
      'source': 'off',
      'image_url': ' https://images.openfoodfacts.org/front.jpg ',
    });
    expect(withImage.imageUrl, 'https://images.openfoodfacts.org/front.jpg');
    expect(withImage.toFoodItem().imageUrl, withImage.imageUrl);
    expect(withImage.toFoodItem().category, 'minuman');
    expect(
      withImage.toCompanion().imageUrl.value,
      'https://images.openfoodfacts.org/front.jpg',
    );

    for (final raw in [null, '', 'http://insecure.example/a.jpg', 42]) {
      final food = BarcodeFood.fromJson({
        'id': 'food-2',
        'name': 'Susu UHT',
        'kcal_100g': 120,
        'source': 'off',
        'image_url': ?raw,
      });
      expect(food.imageUrl, isNull, reason: 'image_url: $raw');
    }
  });

  test('maps HTTP status codes to typed results', () async {
    Future<BarcodeLookupResult> respond(int status, String body) {
      final client = MockClient((_) async => http.Response(body, status));
      return HttpBarcodeService(
        client: client,
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => 'token',
      ).lookup('12345678');
    }

    expect(await respond(404, '{"found":false}'), isA<BarcodeNotFound>());
    expect(await respond(200, '{"found":false}'), isA<BarcodeNotFound>());

    final quota = await respond(
      429,
      '{"error":"quota_exhausted","quota":{"limit":60,"used":60,'
      '"remaining":0}}',
    ) as BarcodeQuotaExhausted;
    expect(quota.quota!.limit, 60);
    expect(quota.quota!.used, 60);
    expect(quota.quota!.remaining, 0);

    expect(
      await respond(502, '{"error":"off_unavailable"}'),
      isA<BarcodeUnavailable>(),
    );
    expect(
      await respond(401, '{"error":"unauthorized"}'),
      isA<BarcodeUnauthorized>(),
    );
    expect(
      await respond(400, '{"error":"invalid_barcode"}'),
      isA<BarcodeInvalidBarcode>(),
    );
    expect(await respond(200, 'not json'), isA<BarcodeUnavailable>());
    expect(
      await respond(200, '{"found":true,"food":{"id":"x"}}'),
      isA<BarcodeUnavailable>(),
    );
  });

  test('network errors and missing tokens are handled gracefully', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      throw http.ClientException('offline');
    });
    final service = HttpBarcodeService(
      client: client,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => null,
    );
    final result = await service.lookup('12345678');

    expect(result, isA<BarcodeUnavailable>());
    expect(captured.headers.containsKey('Authorization'), isFalse);
  });

  group('401 recovery', () {
    test('refreshes the session once and retries with the new token', () async {
      var token = 'expired';
      final seenTokens = <String?>[];
      final client = MockClient((request) async {
        final auth = request.headers['Authorization'];
        seenTokens.add(auth);
        if (auth != 'Bearer fresh') {
          return http.Response('{"error":"unauthorized"}', 401);
        }
        return http.Response('{"found":false}', 200);
      });
      var refreshes = 0;
      var signOuts = 0;

      final service = HttpBarcodeService(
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

      final result = await service.lookup('12345678');
      expect(result, isA<BarcodeNotFound>());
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

      final service = HttpBarcodeService(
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

      final result = await service.lookup('12345678');
      expect(result, isA<BarcodeUnauthorized>());
      expect(calls, 1);
      expect(signOuts, 1);
    });

    test('refresh that throws signs out and returns unauthorized', () async {
      var signOuts = 0;
      final service = HttpBarcodeService(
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

      final result = await service.lookup('12345678');
      expect(result, isA<BarcodeUnauthorized>());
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

      final service = HttpBarcodeService(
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

      final result = await service.lookup('12345678');
      expect(result, isA<BarcodeUnauthorized>());
      expect(signOuts, 1);
      expect(seenTokens, ['Bearer old', 'Bearer new']);
    });
  });
}
