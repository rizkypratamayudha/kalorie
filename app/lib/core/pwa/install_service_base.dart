import 'package:flutter/foundation.dart';

/// Result of a native install prompt triggered by the user.
enum InstallPromptOutcome { accepted, dismissed, unavailable }

/// Platform seam for "add to home screen" support.
///
/// The web implementation captures `beforeinstallprompt`, detects standalone
/// display mode and iOS Safari/Chrome; the stub keeps every capability off on
/// other platforms so tests and native builds stay deterministic.
abstract class InstallService extends ChangeNotifier {
  /// True when the app is already running as an installed PWA.
  bool get isStandalone;

  /// True on iOS/iPadOS browsers (Safari and Chrome on iOS), where the install
  /// flow is manual through the share sheet.
  bool get isIOS;

  /// True when a captured `beforeinstallprompt` event can be shown.
  bool get canInstall;

  /// Shows the browser install prompt and resolves with the user's choice.
  Future<InstallPromptOutcome> promptInstall();

  /// Whether an install entry point should be visible at all.
  bool get showInstallOffer => !isStandalone && (canInstall || isIOS);
}
