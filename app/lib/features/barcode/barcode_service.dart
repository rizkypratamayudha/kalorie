import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/auth/auth_retry.dart';
import 'barcode_models.dart';

/// Looks up a barcode through the `barcode-lookup` Edge Function.
abstract interface class BarcodeService {
  Future<BarcodeLookupResult> lookup(String barcode);
}

/// HTTP implementation of [BarcodeService].
///
/// Never throws for expected failures: network errors, timeouts and malformed
/// responses are mapped to [BarcodeUnavailable] so the UI can offer manual
/// search without crashing.
///
/// A 401 triggers the shared recovery flow ([AuthHttpRetrier]): refresh the
/// session once, retry once, and sign out when recovery fails; the final 401
/// maps to [BarcodeUnauthorized].
class HttpBarcodeService implements BarcodeService {
  HttpBarcodeService({
    required this.client,
    required this.baseUrl,
    required this.publishableKey,
    required this.accessToken,
    AuthRecovery? authRecovery,
    this.timeout = const Duration(seconds: 15),
  }) : authRecovery = authRecovery ?? const AuthRecovery();

  final http.Client client;
  final String baseUrl;
  final String publishableKey;
  final String? Function() accessToken;
  final AuthRecovery authRecovery;
  final Duration timeout;

  Uri get _endpoint =>
      Uri.parse('$baseUrl/functions/v1/barcode-lookup');

  @override
  Future<BarcodeLookupResult> lookup(String barcode) async {
    final retrier = AuthHttpRetrier(
      accessToken: accessToken,
      recovery: authRecovery,
    );

    final http.Response response;
    try {
      response = await retrier.send((token) {
        final headers = <String, String>{
          'apikey': publishableKey,
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        };
        return client
            .post(
              _endpoint,
              headers: headers,
              body: jsonEncode({'barcode': barcode}),
            )
            .timeout(timeout);
      });
    } on TimeoutException {
      return const BarcodeUnavailable();
    } on Object {
      return const BarcodeUnavailable();
    }

    final body = _decodeBody(response.body);

    switch (response.statusCode) {
      case 200:
        if (body == null) return const BarcodeUnavailable();
        final found = body['found'];
        if (found == false) return const BarcodeNotFound();
        if (found != true) return const BarcodeUnavailable();

        final rawFood = body['food'];
        if (rawFood is! Map) return const BarcodeUnavailable();
        try {
          final food = BarcodeFood.fromJson(
            Map<String, dynamic>.from(rawFood),
          );
          final source = body['source'];
          return BarcodeFound(
            food: food,
            source: source is String && source.isNotEmpty ? source : 'off',
          );
        } on Object {
          return const BarcodeUnavailable();
        }
      case 404:
        return const BarcodeNotFound();
      case 400:
        return const BarcodeInvalidBarcode();
      case 401:
        return const BarcodeUnauthorized();
      case 429:
        return BarcodeQuotaExhausted(
          quota: BarcodeQuota.tryParse(body?['quota']),
        );
      default:
        return const BarcodeUnavailable();
    }
  }

  Map<String, dynamic>? _decodeBody(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } on Object {
      return null;
    }
    return null;
  }
}
