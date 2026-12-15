import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/pwa/app_update_service.dart';
import 'package:kalori/core/pwa/update_available_banner.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

class FakeAppUpdateService extends AppUpdateService {
  FakeAppUpdateService({this.updateAvailable = false});

  @override
  bool updateAvailable;

  int applyCalls = 0;

  void setUpdateAvailable(bool value) {
    updateAvailable = value;
    notifyListeners();
  }

  @override
  Future<void> applyUpdate() async {
    applyCalls++;
  }
}

Widget _wrap(AppUpdateService service) {
  return ProviderScope(
    overrides: [appUpdateServiceProvider.overrideWithValue(service)],
    child: MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: UpdateAvailableBanner()),
    ),
  );
}

void main() {
  testWidgets('hidden when no update is waiting', (tester) async {
    final service = FakeAppUpdateService();
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-available-banner')), findsNothing);
    expect(find.byKey(const Key('update-reload-button')), findsNothing);
  });

  testWidgets('shows banner and reload button calls applyUpdate', (
    tester,
  ) async {
    final service = FakeAppUpdateService();
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();
    service.setUpdateAvailable(true);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-available-banner')), findsOneWidget);
    expect(find.text('Versi baru Kaloriku tersedia.'), findsOneWidget);
    expect(find.text('Muat ulang'), findsOneWidget);

    await tester.tap(find.byKey(const Key('update-reload-button')));
    await tester.pumpAndSettle();

    expect(service.applyCalls, 1);
  });
}
