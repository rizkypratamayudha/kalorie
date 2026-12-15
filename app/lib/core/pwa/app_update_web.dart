import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'app_update_base.dart';

AppUpdateService createAppUpdateService() => WebAppUpdateService();

/// Checks the browser's service worker registrations for a waiting worker, on
/// startup, periodically and whenever the tab becomes visible again.
class WebAppUpdateService extends AppUpdateService {
  WebAppUpdateService() {
    _visibilityHandler = ((web.Event event) {
      if (web.document.visibilityState == 'visible') {
        unawaited(_check());
      }
    }).toJS;
    web.document.addEventListener('visibilitychange', _visibilityHandler);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(_check());
    });
    unawaited(_check());
  }

  late final JSFunction _visibilityHandler;
  Timer? _timer;
  web.ServiceWorker? _waiting;
  bool _updateAvailable = false;
  bool _disposed = false;

  @override
  bool get updateAvailable => _updateAvailable;

  Future<void> _check() async {
    if (_disposed || _updateAvailable) return;
    try {
      final navigator = web.window.navigator as JSObject;
      if (!navigator.has('serviceWorker')) return;
      final registrations =
          (await web.window.navigator.serviceWorker.getRegistrations().toDart)
              .toDart;
      for (final registration in registrations) {
        final waiting = registration.waiting;
        if (waiting != null) {
          _waiting = waiting;
          _updateAvailable = true;
          if (!_disposed) notifyListeners();
          return;
        }
      }
    } catch (error) {
      debugPrint('PWA update: check failed: $error');
    }
  }

  @override
  Future<void> applyUpdate() async {
    try {
      final waiting = _waiting;
      if (waiting != null) {
        waiting.postMessage(<String, Object?>{'type': 'SKIP_WAITING'}.jsify());
      }
    } catch (error) {
      debugPrint('PWA update: SKIP_WAITING failed: $error');
    }
    web.window.location.reload();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    web.document.removeEventListener('visibilitychange', _visibilityHandler);
    super.dispose();
  }
}
