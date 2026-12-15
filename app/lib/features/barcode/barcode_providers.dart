import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/supabase/supabase_providers.dart';
import 'barcode_platform.dart';
import 'barcode_service.dart';

/// Whether the live camera scanner is available on this platform.
///
/// The web PWA and native Android/iOS builds use `mobile_scanner`; desktop
/// hosts (and VM widget tests) fall back to manual barcode entry.
final barcodeCameraSupportedProvider = Provider<bool>((ref) {
  return isBarcodeCameraPlatformSupported();
});

/// Service used by the barcode scan flow. Override in tests with a fake so no
/// network or Supabase session is required.
final barcodeServiceProvider = Provider<BarcodeService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final supabase = ref.watch(supabaseClientProvider);
  return HttpBarcodeService(
    client: client,
    baseUrl: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
    accessToken: () => supabase.auth.currentSession?.accessToken,
  );
});
