import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kalori/core/auth/auth_retry.dart';

void main() {
  group('AuthRecovery', () {
    test('refresh returns false when the callback fails or throws', () async {
      final failed = AuthRecovery(refreshSession: () async => false);
      expect(await failed.refresh(), isFalse);

      final throwing = AuthRecovery(
        refreshSession: () async => throw StateError('no refresh token'),
      );
      expect(await throwing.refresh(), isFalse);
    });

    test('refresh returns the callback result when it succeeds', () async {
      final recovery = AuthRecovery(refreshSession: () async => true);
      expect(await recovery.refresh(), isTrue);
    });

    test('signOutSafely swallows sign-out errors', () async {
      var calls = 0;
      final throwing = AuthRecovery(
        signOut: () async {
          calls++;
          throw StateError('offline');
        },
      );
      await throwing.signOutSafely();
      expect(calls, 1);

      var succeeded = 0;
      final ok = AuthRecovery(
        signOut: () async {
          succeeded++;
        },
      );
      await ok.signOutSafely();
      expect(succeeded, 1);
    });

    test('default recovery degrades gracefully without Supabase', () async {
      const recovery = AuthRecovery();
      expect(await recovery.refresh(), isFalse);
      await recovery.signOutSafely();
    });
  });

  group('AuthHttpRetrier', () {
    test('returns non-401 responses without touching recovery', () async {
      var refreshes = 0;
      var signOuts = 0;
      final retrier = AuthHttpRetrier(
        accessToken: () => 'token',
        recovery: AuthRecovery(
          refreshSession: () async {
            refreshes++;
            return true;
          },
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final response = await retrier.send(
        (token) async => http.Response('ok $token', 200),
      );
      expect(response.statusCode, 200);
      expect(response.body, 'ok token');
      expect(refreshes, 0);
      expect(signOuts, 0);
    });

    test('fetches the token per attempt and retries once after refresh', () async {
      var token = 'first';
      final seen = <String?>[];
      final retrier = AuthHttpRetrier(
        accessToken: () => token,
        recovery: AuthRecovery(
          refreshSession: () async {
            token = 'second';
            return true;
          },
        ),
      );

      final response = await retrier.send((attemptToken) async {
        seen.add(attemptToken);
        return http.Response('', attemptToken == 'first' ? 401 : 200);
      });

      expect(response.statusCode, 200);
      expect(seen, ['first', 'second']);
    });

    test('signs out and returns the 401 when refresh fails', () async {
      var signOuts = 0;
      var calls = 0;
      final retrier = AuthHttpRetrier(
        accessToken: () => 'token',
        recovery: AuthRecovery(
          refreshSession: () async => false,
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final response = await retrier.send((_) async {
        calls++;
        return http.Response(jsonEncode({'error': 'unauthorized'}), 401);
      });

      expect(response.statusCode, 401);
      expect(calls, 1);
      expect(signOuts, 1);
    });

    test('signs out and returns the 401 when the retry is still 401', () async {
      var signOuts = 0;
      var calls = 0;
      final retrier = AuthHttpRetrier(
        accessToken: () => 'token',
        recovery: AuthRecovery(
          refreshSession: () async => true,
          signOut: () async {
            signOuts++;
          },
        ),
      );

      final response = await retrier.send((_) async {
        calls++;
        return http.Response('{"error":"unauthorized"}', 401);
      });

      expect(response.statusCode, 401);
      expect(calls, 2);
      expect(signOuts, 1);
    });

    test('propagates network failures from send', () async {
      final retrier = AuthHttpRetrier(
        accessToken: () => 'token',
        recovery: AuthRecovery(refreshSession: () async => false),
      );
      expect(
        () => retrier.send(
          (_) async => throw http.ClientException('offline'),
        ),
        throwsA(isA<http.ClientException>()),
      );
    });
  });
}
