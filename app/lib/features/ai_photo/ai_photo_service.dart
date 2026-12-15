import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/auth/auth_retry.dart';
import 'ai_photo_models.dart';

/// Sends a compressed food photo to the `vision-estimate` Edge Function.
abstract interface class VisionService {
  Future<VisionEstimateResult> estimate({required Uint8List jpegBytes});
}

/// HTTP implementation of [VisionService] using a multipart `image` field.
///
/// Expected failures are returned as sealed results; nothing here throws.
///
/// A 401 triggers the shared recovery flow ([AuthHttpRetrier]): refresh the
/// session once, retry once, and sign out when recovery fails; the final 401
/// maps to [VisionUnauthorized].
class HttpVisionService implements VisionService {
  HttpVisionService({
    required this.client,
    required this.baseUrl,
    required this.publishableKey,
    required this.accessToken,
    AuthRecovery? authRecovery,
    this.timeout = const Duration(seconds: 30),
  }) : authRecovery = authRecovery ?? const AuthRecovery();

  final http.Client client;
  final String baseUrl;
  final String publishableKey;
  final String? Function() accessToken;
  final AuthRecovery authRecovery;
  final Duration timeout;

  Uri get _endpoint => Uri.parse('$baseUrl/functions/v1/vision-estimate');

  @override
  Future<VisionEstimateResult> estimate({
    required Uint8List jpegBytes,
    String filename = 'food.jpg',
  }) async {
    final retrier = AuthHttpRetrier(
      accessToken: accessToken,
      recovery: authRecovery,
    );

    final http.Response response;
    try {
      response = await retrier.send((token) async {
        final request = http.MultipartRequest('POST', _endpoint);
        request.headers['apikey'] = publishableKey;
        if (token != null && token.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $token';
        }
        request.files.add(
          http.MultipartFile.fromBytes(
            'image',
            jpegBytes,
            filename: filename,
          ),
        );
        final streamed = await client.send(request).timeout(timeout);
        return http.Response.fromStream(streamed).timeout(timeout);
      });
    } on TimeoutException {
      return const VisionProviderError();
    } on http.ClientException {
      return const VisionOffline();
    } on Object {
      return const VisionProviderError();
    }

    final body = _decodeBody(response.body);

    switch (response.statusCode) {
      case 200:
        if (body == null) return const VisionProviderError();
        final rawCandidates = body['candidates'];
        if (rawCandidates is! List) return const VisionProviderError();
        try {
          final candidates = <AiCandidate>[];
          for (final raw in rawCandidates.take(3)) {
            if (raw is! Map) continue;
            candidates.add(
              AiCandidate.fromJson(Map<String, dynamic>.from(raw)),
            );
          }
          return VisionEstimateSuccess(
            candidates: candidates,
            quota: AiQuota.tryParse(body['quota']),
          );
        } on Object {
          return const VisionProviderError();
        }
      case 400:
        return const VisionInvalidImage();
      case 401:
        return const VisionUnauthorized();
      case 429:
        return VisionQuotaExhausted(quota: AiQuota.tryParse(body?['quota']));
      case 502:
      case 503:
      case 504:
        return const VisionProviderError();
      default:
        return const VisionProviderError();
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
