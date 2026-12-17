import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_providers.dart';
import '../core/db/app_database.dart';
import '../core/db/db_dates.dart';
import '../core/sync/initial_sync_gate.dart';
import '../features/account/presentation/account_page.dart';
import '../features/account/presentation/edit_profile_page.dart';
import '../features/activity/presentation/activity_page.dart';
import '../features/ai_photo/presentation/ai_photo_page.dart';
import '../features/auth/presentation/login_page.dart';
import '../features/auth/presentation/reset_password_page.dart';
import '../features/barcode/presentation/barcode_scan_page.dart';
import '../features/dev/design_lab/fuel/fuel_design_lab_page.dart';
import '../features/dev/design_lab/fuel/fuel_tokens.dart';
import '../features/dev/presentation/components_page.dart';
import '../features/diary/presentation/home_page.dart';
import '../features/foods/food_format.dart';
import '../features/foods/presentation/custom_food_page.dart';
import '../features/foods/presentation/food_search_page.dart';
import '../features/foods/presentation/recipe_builder_page.dart';
import '../features/insights/presentation/history_page.dart';
import '../features/legal/legal_content.dart';
import '../features/legal/legal_page.dart';
import '../features/onboarding/onboarding_providers.dart';
import '../features/onboarding/presentation/onboarding_page.dart';
import '../features/weight/presentation/weight_page.dart';
import 'app_shell.dart';

/// Refresh notifier owned by the router provider so it can be disposed in a
/// defined order together with the [GoRouter].
class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final sessionNotifier = ref.watch(sessionNotifierProvider);
  final guardEnabled = ref.watch(authGuardEnabledProvider);

  final profileRefresh = _RouterRefreshNotifier();

  if (guardEnabled) {
    // Keep the signed-in user's profile loaded while the guard is active and
    // re-run redirects whenever its state settles or changes (e.g. right after
    // onboarding saves the profile). `listen` instead of `watch` so the router
    // instance is not recreated on every profile state change.
    ref.listen<AsyncValue<Profile?>>(profileProvider, (previous, next) {
      profileRefresh.refresh();
    });
    // The first sync can restore a profile on a fresh device; re-run redirects
    // when the gate opens so the guard can choose dashboard vs onboarding.
    ref.listen<InitialSyncGateStatus>(initialSyncGateProvider, (
      previous,
      next,
    ) {
      profileRefresh.refresh();
    });
  }

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: Listenable.merge([sessionNotifier, profileRefresh]),
    redirect: (context, state) {
      if (!guardEnabled) {
        return null;
      }

      final location = state.matchedLocation;
      final isLogin = location == '/masuk';
      final isOnboarding = location == '/onboarding';
      final isResetPassword = location == '/reset-password';
      final isDevRoute = kDebugMode && location.startsWith('/dev/');
      final isLegalRoute = location.startsWith('/legal/');

      final session = sessionNotifier.value;
      final isRecovery =
          sessionNotifier is AuthSessionNotifier &&
          sessionNotifier.isPasswordRecovery;
      if (isRecovery) {
        return isResetPassword ? null : '/reset-password';
      }

      // Dev gallery and legal documents stay reachable without a session.
      if (isDevRoute || isLegalRoute) {
        return null;
      }

      if (session == null) {
        if (isLogin) {
          return null;
        }
        final from = Uri.encodeComponent(state.uri.toString());
        return '/masuk?from=$from';
      }

      // A non-recovery session should not stay on the reset-password screen.
      if (isResetPassword) {
        return '/';
      }

      final profileState = ref.read(profileProvider);
      // Keep the current location while the profile is loading (no flash).
      if (profileState.isLoading) {
        return null;
      }
      // A local read failure must not trap the user in a redirect loop.
      if (profileState.hasError) {
        return null;
      }

      final profile = profileState.value;
      // Guard against a stale profile from a previous session user.
      final hasProfile = profile != null && profile.id == session.user.id;

      if (!hasProfile) {
        // On a fresh device the profile may still be on its way from the
        // initial sync pull. Do not bounce a returning user into onboarding
        // while that first sync is in flight.
        if (ref.read(initialSyncGateProvider) ==
            InitialSyncGateStatus.checking) {
          return isLogin ? '/' : null;
        }
        return isOnboarding ? null : '/onboarding';
      }

      if (isOnboarding) {
        return '/';
      }

      if (isLogin) {
        final from = state.uri.queryParameters['from'];
        if (from != null &&
            from.startsWith('/') &&
            !from.startsWith('//') &&
            !from.startsWith('/masuk') &&
            !from.startsWith('/onboarding')) {
          return from;
        }
        return '/';
      }

      return null;
    },
    routes: [
      GoRoute(path: '/masuk', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (context, state) => const HomePage()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/riwayat',
                builder: (context, state) => const HistoryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/berat',
                builder: (context, state) => const WeightPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/akun',
                builder: (context, state) => const AccountPage(),
              ),
            ],
          ),
        ],
      ),
      // Profile editor (FR-04) sits above the bottom-nav shell so it owns the
      // full wizard flow. Guarded like the logging routes below.
      GoRoute(
        path: '/akun/profil',
        builder: (context, state) => const EditProfilePage(),
      ),
      GoRoute(
        path: '/aktivitas',
        builder: (context, state) => const ActivityPage(),
      ),
      // Logging flows sit on the root navigator above the bottom-nav shell.
      // They are not public: the redirect above sends signed-out users to
      // `/masuk` and users without a profile to `/onboarding`.
      GoRoute(
        path: '/catat/cari',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          DateTime? date;
          final rawDate = params['date'];
          if (rawDate != null) {
            try {
              date = parseDayKey(rawDate);
            } on FormatException {
              date = null;
            }
          }
          return FoodSearchPage(
            initialMeal: mealFromQuery(params['meal']),
            initialDate: date,
            showCatatChooser: params['chooser'] == '1',
          );
        },
      ),
      GoRoute(
        path: '/catat/scan',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return BarcodeScanPage(
            initialMeal: mealFromQuery(params['meal']),
            initialDate: _parseDateQuery(params['date']),
          );
        },
      ),
      GoRoute(
        path: '/catat/foto',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return AiPhotoPage(
            initialMeal: mealFromQuery(params['meal']),
            initialDate: _parseDateQuery(params['date']),
          );
        },
      ),
      GoRoute(
        path: '/catat/custom',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return CustomFoodPage(
            foodId: params['id'],
            initialName: params['name'],
            initialBarcode: params['barcode'],
            initialKcal: params['kcal'],
            initialProtein: params['protein'],
            initialCarb: params['carb'],
            initialFat: params['fat'],
            initialFiber: params['fiber'],
          );
        },
      ),
      GoRoute(
        path: '/catat/resep',
        builder: (context, state) => const RecipeBuilderPage(),
      ),
      // Legal documents are public so they can be read from the login screen
      // and from the account screen alike.
      GoRoute(
        path: '/legal/privacy',
        builder: (context, state) =>
            const LegalPage(document: legalPrivacyDocument),
      ),
      GoRoute(
        path: '/legal/terms',
        builder: (context, state) =>
            const LegalPage(document: legalTermsDocument),
      ),
      GoRoute(
        path: '/legal/disclaimer',
        builder: (context, state) =>
            const LegalPage(document: legalDisclaimerDocument),
      ),
      GoRoute(
        path: '/legal/licenses',
        builder: (context, state) =>
            const LegalPage(document: legalLicensesDocument),
      ),
      if (kDebugMode) ...[
        GoRoute(
          path: '/dev/components',
          builder: (context, state) => const ComponentsPage(),
        ),
        // Isolated visual-direction lab ("Fuel"). Public dev route, no session
        // or database needed: /dev/designlab/fuel?screen=…&theme=…
        GoRoute(
          path: '/dev/designlab/fuel',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return FuelDesignLabPage(
              initialScreen: FuelLabScreen.parse(params['screen']),
              initialTheme: FuelLabTheme.parse(params['theme']),
            );
          },
        ),
      ],
    ],
  );

  ref.onDispose(() {
    router.dispose();
    profileRefresh.dispose();
  });

  return router;
});

DateTime? _parseDateQuery(String? raw) {
  if (raw == null) return null;
  try {
    return parseDayKey(raw);
  } on FormatException {
    return null;
  }
}
