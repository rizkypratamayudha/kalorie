import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/supabase/supabase_providers.dart';
import 'ai_photo_service.dart';
import 'food_image_picker.dart';

/// Vision service used by the AI photo flow. Override in tests with a fake.
final visionServiceProvider = Provider<VisionService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final supabase = ref.watch(supabaseClientProvider);
  return HttpVisionService(
    client: client,
    baseUrl: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
    accessToken: () => supabase.auth.currentSession?.accessToken,
  );
});

/// Image picker used by the AI photo page. Override in tests with a fake that
/// returns fixture bytes instead of opening the camera/gallery.
final foodImagePickerProvider = Provider<FoodImagePicker>((ref) {
  return ImagePickerFoodImagePicker();
});
