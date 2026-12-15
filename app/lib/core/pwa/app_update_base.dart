import 'package:flutter/foundation.dart';

/// Platform seam for detecting a newer app shell waiting to activate.
abstract class AppUpdateService extends ChangeNotifier {
  /// True when a service worker update is installed and waiting.
  bool get updateAvailable;

  /// Activates the waiting worker (SKIP_WAITING) and reloads the app.
  Future<void> applyUpdate();
}
