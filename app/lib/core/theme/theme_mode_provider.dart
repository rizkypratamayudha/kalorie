import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../db/db_providers.dart';

/// Local-only `meta` key for the device-wide theme preference.
const String themeModeMetaKey = 'theme_mode';

/// Device-wide theme preference (Sistem / Terang / Gelap).
///
/// Defaults to [ThemeMode.system] and never touches the database while
/// building, so widget tests that mount `KaloriApp` without a database keep
/// working. The persisted value is loaded once at startup by `AppBootstrap`
/// (meta survives sign-out and account switches) and written on every change.
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  /// Restores the saved preference from the local `meta` table (best effort).
  Future<void> loadFromDb() async {
    try {
      final db = ref.read(appDatabaseProvider);
      state = parseThemeMode(await db.syncDao.getMeta(themeModeMetaKey));
    } catch (_) {
      // Keep the default when storage is unavailable.
    }
  }

  /// Applies [mode] immediately and persists it for the next launch.
  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    try {
      final db = ref.read(appDatabaseProvider);
      await db.syncDao.setMeta(themeModeMetaKey, themeModeToStorage(mode));
    } catch (_) {
      // The UI still follows the chosen mode for this session.
    }
  }
}

ThemeMode parseThemeMode(String? raw) => switch (raw) {
  'light' => ThemeMode.light,
  'dark' => ThemeMode.dark,
  _ => ThemeMode.system,
};

String themeModeToStorage(ThemeMode mode) => switch (mode) {
  ThemeMode.light => 'light',
  ThemeMode.dark => 'dark',
  ThemeMode.system => 'system',
};
