import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/app_bootstrap.dart';
import 'core/config/app_config.dart';
import 'core/sync/sync_providers.dart';
import 'core/sync/sync_ui_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );

  runApp(
    ProviderScope(
      overrides: [
        // Production only: expose the live sync controller state to the UI.
        // Widget tests mount `KaloriApp` directly without this override, so
        // `syncStatusViewProvider` stays `null` and never touches Supabase.
        syncStatusViewProvider.overrideWith(
          (ref) => ref.watch(syncControllerProvider),
        ),
      ],
      child: const AppBootstrap(child: KaloriApp()),
    ),
  );
}
