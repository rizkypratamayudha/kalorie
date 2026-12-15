import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'install_service_base.dart';

InstallService createInstallService() => WebInstallService();

/// Minimal binding for the `beforeinstallprompt` event, which is not part of
/// `package:web`'s DOM typings.
@JS()
extension type _BeforeInstallPromptEvent._(JSObject _) implements JSObject {
  external void preventDefault();
  external JSPromise<JSAny?> prompt();
  external JSPromise<_PromptUserChoice> get userChoice;
}

@JS()
extension type _PromptUserChoice._(JSObject _) implements JSObject {
  external String get outcome;
}

class WebInstallService extends InstallService {
  WebInstallService() {
    _isIOS = _detectIOS();
    _standaloneMedia = web.window.matchMedia('(display-mode: standalone)');
    _displayModeHandler = ((web.Event event) {
      _notify();
    }).toJS;
    _standaloneMedia.addEventListener('change', _displayModeHandler);
    web.window.onbeforeinstallprompt = ((web.Event event) {
      _handleBeforeInstallPrompt(event);
    }).toJS;
    web.window.onappinstalled = ((web.Event event) {
      _handleAppInstalled();
    }).toJS;
  }

  late final bool _isIOS;
  late final web.MediaQueryList _standaloneMedia;
  late final JSFunction _displayModeHandler;
  _BeforeInstallPromptEvent? _promptEvent;
  bool _installed = false;
  bool _disposed = false;

  @override
  bool get isIOS => _isIOS;

  @override
  bool get isStandalone {
    if (_installed) return true;
    if (_standaloneMedia.matches) return true;
    // iOS Safari exposes `navigator.standalone` only in standalone mode.
    final navigator = web.window.navigator as JSObject;
    final standalone = navigator.getProperty<JSAny?>('standalone'.toJS);
    return standalone.dartify() == true;
  }

  @override
  bool get canInstall => _promptEvent != null && !isStandalone;

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    final event = _promptEvent;
    if (event == null) return InstallPromptOutcome.unavailable;
    // A deferred prompt can only be used once.
    _promptEvent = null;
    _notify();
    try {
      await event.prompt().toDart;
      final choice = await event.userChoice.toDart;
      return choice.outcome == 'accepted'
          ? InstallPromptOutcome.accepted
          : InstallPromptOutcome.dismissed;
    } catch (error) {
      debugPrint('PWA install: prompt failed: $error');
      return InstallPromptOutcome.unavailable;
    }
  }

  void _handleBeforeInstallPrompt(web.Event event) {
    event.preventDefault();
    _promptEvent = _BeforeInstallPromptEvent._(event);
    _notify();
  }

  void _handleAppInstalled() {
    _installed = true;
    _promptEvent = null;
    _notify();
  }

  bool _detectIOS() {
    final userAgent = web.window.navigator.userAgent;
    if (userAgent.contains('iPhone') ||
        userAgent.contains('iPad') ||
        userAgent.contains('iPod')) {
      return true;
    }
    // iPadOS 13+ reports a desktop Macintosh UA but still has touch points.
    return userAgent.contains('Macintosh') &&
        web.window.navigator.maxTouchPoints > 1;
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _standaloneMedia.removeEventListener('change', _displayModeHandler);
    web.window.onbeforeinstallprompt = null;
    web.window.onappinstalled = null;
    super.dispose();
  }
}
