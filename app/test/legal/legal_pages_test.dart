import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/app/router.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/legal/legal_content.dart';
import 'package:kalori/features/legal/legal_links.dart';
import 'package:kalori/features/legal/legal_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _userA = '00000000-0000-4000-8000-00000000000a';

const Map<String, LegalDocument> _docsById = <String, LegalDocument>{
  'privacy': legalPrivacyDocument,
  'terms': legalTermsDocument,
  'disclaimer': legalDisclaimerDocument,
  'licenses': legalLicensesDocument,
};

Session _fakeSession(String userId) {
  return Session(
    accessToken: 'token-$userId',
    tokenType: 'bearer',
    user: User(
      id: userId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

Future<void> _insertProfile(AppDatabase db, String userId) async {
  await db.profileDao.upsertProfile(
    ProfilesCompanion.insert(
      id: userId,
      sex: Sex.female,
      birthDate: '1998-01-01',
      heightCm: 160,
      activityLevel: ActivityLevel.light,
      goalType: GoalType.maintain,
      targetKcal: 1800,
      proteinG: 90,
      carbG: 200,
      fatG: 50,
    ),
  );
}

class _AppHarness {
  _AppHarness({Session? session}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sessions = ValueNotifier<Session?>(session);
    container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(true),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
        onboardingSyncTriggerProvider.overrideWithValue(() {}),
      ],
    );
  }

  late final AppDatabase db;
  late final ValueNotifier<Session?> sessions;
  late final ProviderContainer container;

  Widget build() {
    return UncontrolledProviderScope(
      container: container,
      child: const KaloriApp(),
    );
  }

  Future<void> dispose() async {
    container.dispose();
    sessions.dispose();
    await db.close();
  }
}

String _flatten(LegalDocument document) {
  final buffer = StringBuffer()
    ..writeln(document.title)
    ..writeln(document.updatedLabel)
    ..writeln(document.intro);
  for (final section in document.sections) {
    buffer
      ..writeln(section.heading)
      ..writeln(section.paragraphs.join('\n'))
      ..writeln(section.bullets.join('\n'));
  }
  return buffer.toString();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('legal documents carry the required Indonesian content', () {
    final privacy = _flatten(legalPrivacyDocument);
    for (final needle in <String>[
      'Supabase',
      'Google Gemini',
      'Open Food Facts',
      'Cloudflare',
      'PostHog',
      'Sentry',
      'Row Level Security',
      'UU PDP',
      'Ekspor JSON/CSV',
      'Hapus akun',
      kLegalContactEmail,
      '15 Desember 2026',
    ]) {
      expect(privacy, contains(needle), reason: 'privacy missing $needle');
    }

    final terms = _flatten(legalTermsDocument);
    for (final needle in <String>[
      'Layanan',
      'Akun pengguna',
      'Penggunaan yang dilarang',
      'Konten pengguna',
      'Batasan tanggung jawab',
      'Perubahan dan penghentian layanan',
      'hukum Republik Indonesia',
    ]) {
      expect(terms, contains(needle), reason: 'terms missing $needle');
    }

    final disclaimer = _flatten(legalDisclaimerDocument);
    for (final needle in <String>[
      'Bukan nasihat medis',
      'Konsultasi tenaga kesehatan',
      '1.200 kkal',
      '1.500 kkal',
      'TKPI',
      'working copy',
    ]) {
      expect(
        disclaimer,
        contains(needle),
        reason: 'disclaimer missing $needle',
      );
    }

    final licenses = _flatten(legalLicensesDocument);
    for (final needle in <String>[
      'TKPI',
      'belum untuk distribusi komersial',
      'Estimasi porsi rumah tangga',
      'Open Database License',
      'ODbL',
      'Open Food Facts',
      'Space Grotesk',
      'Plus Jakarta Sans',
      'SIL Open Font License 1.1',
      'Flutter',
      'BSD',
      'THIRD_PARTY_NOTICES.md',
    ]) {
      expect(licenses, contains(needle), reason: 'licenses missing $needle');
    }
  });

  testWidgets('every /legal/* route renders signed out and stays public', (
    tester,
  ) async {
    final harness = _AppHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);

    final router = harness.container.read(routerProvider);
    for (final entry in _docsById.entries) {
      router.go('/legal/${entry.key}');
      await tester.pumpAndSettle();

      expect(find.byKey(Key(entry.value.pageKeyName)), findsOneWidget);
      expect(find.text(entry.value.title), findsOneWidget);
      expect(find.byKey(const Key('login-page')), findsNothing);

      await _tap(tester, find.byKey(const Key('legal-back')));
      expect(find.byKey(const Key('login-page')), findsOneWidget);
    }
  });

  testWidgets('every /legal/* route renders for a signed-in user', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await _insertProfile(harness.db, _userA);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    final router = harness.container.read(routerProvider);
    for (final entry in _docsById.entries) {
      router.go('/legal/${entry.key}');
      await tester.pumpAndSettle();

      expect(find.byKey(Key(entry.value.pageKeyName)), findsOneWidget);
      expect(find.text(entry.value.title), findsOneWidget);
      expect(find.byKey(const Key('home-page')), findsNothing);

      await _tap(tester, find.byKey(const Key('legal-back')));
      expect(find.byKey(const Key('home-page')), findsOneWidget);
    }
  });

  testWidgets('legal links push each legal page and back returns', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            key: Key('legal-links-home'),
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: LegalLinks(),
            ),
          ),
        ),
        for (final entry in _docsById.entries)
          GoRoute(
            path: '/legal/${entry.key}',
            builder: (context, state) =>
                LegalPage(document: entry.value),
          ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();

    for (final entry in _docsById.entries) {
      await _tap(tester, find.byKey(Key('legal-link-${entry.key}')));
      expect(find.byKey(Key(entry.value.pageKeyName)), findsOneWidget);
      expect(find.text(entry.value.title), findsWidgets);

      await _tap(tester, find.byKey(const Key('legal-back')));
      expect(find.byKey(const Key('legal-links-home')), findsOneWidget);
    }
  });

  testWidgets('login page legal links open terms and privacy', (
    tester,
  ) async {
    final harness = _AppHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('login-terms-link')));
    expect(find.byKey(const Key('legal-terms-page')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('legal-back')));
    expect(find.byKey(const Key('login-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('login-privacy-link')));
    expect(find.byKey(const Key('legal-privacy-page')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('legal-back')));
    expect(find.byKey(const Key('login-page')), findsOneWidget);
  });
}
