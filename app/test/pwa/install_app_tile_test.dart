import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/pwa/install_app_tile.dart';
import 'package:kalori/core/pwa/install_service.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

class FakeInstallService extends InstallService {
  FakeInstallService({
    this.canInstall = false,
    this.isIOS = false,
    this.isStandalone = false,
    this.outcome = InstallPromptOutcome.accepted,
  });

  @override
  bool canInstall;

  @override
  bool isIOS;

  @override
  bool isStandalone;

  InstallPromptOutcome outcome;
  int promptCalls = 0;

  void update({bool? canInstall, bool? isIOS, bool? isStandalone}) {
    if (canInstall != null) this.canInstall = canInstall;
    if (isIOS != null) this.isIOS = isIOS;
    if (isStandalone != null) this.isStandalone = isStandalone;
    notifyListeners();
  }

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    promptCalls++;
    return outcome;
  }
}

Widget _wrap(InstallService service) {
  return ProviderScope(
    overrides: [installServiceProvider.overrideWithValue(service)],
    child: MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: InstallAppTile(),
        ),
      ),
    ),
  );
}

void main() {
  test(
    'default non-web install service reports everything unavailable',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final service = container.read(installServiceProvider);
      expect(service.canInstall, isFalse);
      expect(service.isIOS, isFalse);
      expect(service.isStandalone, isFalse);
      expect(service.showInstallOffer, isFalse);
      expect(await service.promptInstall(), InstallPromptOutcome.unavailable);
    },
  );

  testWidgets('available prompt shows tile and button triggers prompt', (
    tester,
  ) async {
    final service = FakeInstallService(canInstall: true);
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('install-app-tile')), findsOneWidget);
    expect(find.byKey(const Key('install-app-button')), findsOneWidget);
    expect(find.text('Pasang aplikasi'), findsWidgets);

    await tester.tap(find.byKey(const Key('install-app-button')));
    await tester.pumpAndSettle();

    expect(service.promptCalls, 1);
    expect(find.text('Kaloriku siap dipasang di layar utama.'), findsOneWidget);
  });

  testWidgets('dismissed prompt still resolves without error', (tester) async {
    final service = FakeInstallService(
      canInstall: true,
      outcome: InstallPromptOutcome.dismissed,
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('install-app-button')));
    await tester.pumpAndSettle();

    expect(service.promptCalls, 1);
    expect(tester.takeException(), isNull);
    expect(find.text('Kaloriku siap dipasang di layar utama.'), findsNothing);
  });

  testWidgets('unavailable desktop browser hides the tile', (tester) async {
    final service = FakeInstallService();
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('install-app-tile')), findsNothing);
    expect(find.byKey(const Key('install-app-button')), findsNothing);
  });

  testWidgets(
    'iOS opens the manual instructions sheet and Mengerti closes it',
    (tester) async {
      final service = FakeInstallService(isIOS: true);
      addTearDown(service.dispose);

      await tester.pumpWidget(_wrap(service));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('install-app-tile')), findsOneWidget);
      await tester.tap(find.byKey(const Key('install-app-button')));
      await tester.pumpAndSettle();

      expect(service.promptCalls, 0);
      expect(find.byKey(const Key('ios-install-sheet')), findsOneWidget);
      expect(find.textContaining('Bagikan'), findsWidgets);
      expect(find.text('Pilih Tambahkan ke Layar Utama.'), findsOneWidget);
      expect(find.textContaining('Ketuk Tambah'), findsOneWidget);
      expect(find.text('Mengerti'), findsOneWidget);

      await tester.tap(find.byKey(const Key('ios-install-sheet-close')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ios-install-sheet')), findsNothing);
    },
  );

  testWidgets('standalone app hides the tile in every mode', (tester) async {
    final service = FakeInstallService(
      canInstall: true,
      isIOS: true,
      isStandalone: true,
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('install-app-tile')), findsNothing);
    expect(find.byKey(const Key('install-app-button')), findsNothing);
  });

  testWidgets('tile reacts when the install service becomes available', (
    tester,
  ) async {
    final service = FakeInstallService();
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrap(service));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-app-tile')), findsNothing);

    service.update(canInstall: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-app-tile')), findsOneWidget);

    service.update(isStandalone: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-app-tile')), findsNothing);
  });
}
