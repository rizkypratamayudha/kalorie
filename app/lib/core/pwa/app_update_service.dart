import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_update_base.dart';
import 'app_update_stub.dart'
    if (dart.library.js_interop) 'app_update_web.dart'
    as platform;

export 'app_update_base.dart';

/// App-wide update detector. Overridable in widget tests with a fake.
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  final service = platform.createAppUpdateService();
  ref.onDispose(service.dispose);
  return service;
});
