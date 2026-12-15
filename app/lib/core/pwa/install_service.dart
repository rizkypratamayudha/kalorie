import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'install_service_base.dart';
import 'install_service_stub.dart'
    if (dart.library.js_interop) 'install_service_web.dart'
    as platform;

export 'install_service_base.dart';

/// App-wide install capability. Overridable in widget tests with a fake.
final installServiceProvider = Provider<InstallService>((ref) {
  final service = platform.createInstallService();
  ref.onDispose(service.dispose);
  return service;
});
