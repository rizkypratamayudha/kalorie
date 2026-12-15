import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalori/core/auth/auth_retry.dart';
import 'package:kalori/features/account/delete_account/delete_account_service.dart';

void main() {
  test('posts to delete-account with apikey and bearer token', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(jsonEncode({'deleted': true}), 200);
    });

    final service = HttpDeleteAccountService(
      client: client,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => 'token-123',
    );
    final result = await service.deleteAccount();

    expect(captured.method, 'POST');
    expect(
      captured.url.toString(),
      'https://example.supabase.co/functions/v1/delete-account',
    );
    expect(captured.headers['apikey'], 'pk-test');
    expect(captured.headers['Authorization'], 'Bearer token-123');
    expect(captured.headers['Content-Type'], 'application/json');
    expect(jsonDecode(captured.body), <String, dynamic>{});
    expect(result, isA<DeleteAccountSuccess>());
    expect(result.isSuccess, isTrue);
    expect(result.errorMessage, isNull);
  });

  test('maps 401 and 5xx to typed failures', () async {
    Future<DeleteAccountResult> respond(int status, String body) {
      final client = MockClient((_) async => http.Response(body, status));
      return HttpDeleteAccountService(
        client: client,
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'pk-test',
        accessToken: () => 'token',
      ).deleteAccount();
    }

    final unauthorized = await respond(401, '{"error":"unauthorized"}');
    expect(unauthorized, isA<DeleteAccountUnauthorized>());
    expect(unauthorized.isSuccess, isFalse);
    expect(unauthorized.errorMessage, DeleteAccountUnauthorized.message);

    for (final status in <int>[500, 502, 503]) {
      final failure = await respond(status, '{"error":"delete_failed"}');
      expect(failure, isA<DeleteAccountFailure>());
      expect(failure.errorMessage, DeleteAccountFailure.defaultMessage);
    }

    final methodNotAllowed = await respond(405, '{"error":"method_not_allowed"}');
    expect(methodNotAllowed, isA<DeleteAccountFailure>());
  });

  test('maps network errors and timeouts to a failure without throwing', () async {
    final throwing = HttpDeleteAccountService(
      client: MockClient((_) async => throw http.ClientException('offline')),
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => 'token',
    );
    final clientError = await throwing.deleteAccount();
    expect(clientError, isA<DeleteAccountFailure>());
    expect(clientError.errorMessage, DeleteAccountFailure.networkMessage);

    final hanging = HttpDeleteAccountService(
      client: MockClient((_) => Completer<http.Response>().future),
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => 'token',
      timeout: const Duration(milliseconds: 10),
    );
    final timedOut = await hanging.deleteAccount();
    expect(timedOut, isA<DeleteAccountFailure>());
    expect(timedOut.errorMessage, DeleteAccountFailure.networkMessage);
  });

  test('omits Authorization when there is no session token', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response('{"error":"unauthorized"}', 401);
    });
    final service = HttpDeleteAccountService(
      client: client,
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'pk-test',
      accessToken: () => null,
    );
    final result = await service.deleteAccount();

    expect(captured.headers.containsKey('Authorization'), isFalse);
    expect(result, isA<DeleteAccountUnauthorized>());
  });

  group('401 recovery', () {
    test('refreshes once and retries with the new token', () async {
      var token = 'expired';
      final seenTokens = <String?>[];
      final client = MockClient((request) async {
        final auth = request.headers['Authorization'];
        seenTokens.add(auth);
        if (auth != 'Bearer fresh') {
          return http.Response('{"error":"unauthorized"}', 401);
        }
        return http.Response('{"deleted":true}', 200);
      });
      var refreshes = 0;
      var signOuts = 0;

      final service = HttpDeleteAccountService(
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

      final result = await service.deleteAccount();
      expect(result, isA<DeleteAccountSuccess>());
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

      final service = HttpDeleteAccountService(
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

      final result = await service.deleteAccount();
      expect(result, isA<DeleteAccountUnauthorized>());
      expect(calls, 1);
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

      final service = HttpDeleteAccountService(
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

      final result = await service.deleteAccount();
      expect(result, isA<DeleteAccountUnauthorized>());
      expect(signOuts, 1);
      expect(seenTokens, ['Bearer old', 'Bearer new']);
    });
  });
}
