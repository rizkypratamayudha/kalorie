import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../onboarding/onboarding_providers.dart';
import '../../onboarding/presentation/onboarding_page.dart';

/// Profile and target editor (`/akun/profil`, FR-04).
///
/// Loads the signed-in user's profile and latest weight log, then reuses the
/// onboarding wizard in edit mode. The latest weight is only used to
/// recalculate the target: saving updates the profile row alone and never
/// creates a new weight log.
class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key, this.clock});

  /// Injectable clock for deterministic tests; defaults to [DateTime.now].
  final DateTime Function()? clock;

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  String? _loadedUserId;
  Future<WeightLog?>? _latestWeightFuture;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final userId = ref.watch(currentUserIdProvider);

    if (userId == null) {
      return Scaffold(
        key: const Key('edit-profile-page'),
        backgroundColor: palette.background,
        body: const SafeArea(
          child: Center(
            child: Text(
              'Sesi berakhir. Silakan masuk lagi untuk mengubah profil.',
            ),
          ),
        ),
      );
    }

    if (userId != _loadedUserId) {
      _loadedUserId = userId;
      _latestWeightFuture = ref
          .read(appDatabaseProvider)
          .weightDao
          .latestWeight(userId);
    }

    final profileAsync = ref.watch(profileProvider);
    final profile = profileAsync.value;

    if (profile == null || profile.id != userId) {
      final Widget child;
      if (profileAsync.isLoading) {
        child = const CircularProgressIndicator();
      } else if (profileAsync.hasError) {
        child = const Text('Profil belum bisa dimuat.');
      } else {
        child = const Text('Profil belum tersedia.');
      }
      return Scaffold(
        key: const Key('edit-profile-page'),
        backgroundColor: palette.background,
        body: SafeArea(child: Center(child: child)),
      );
    }

    return FutureBuilder<WeightLog?>(
      future: _latestWeightFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            key: const Key('edit-profile-page'),
            backgroundColor: palette.background,
            body: const SafeArea(
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return OnboardingPage(
          key: const Key('edit-profile-page'),
          editing: true,
          initialProfile: profile,
          initialWeightKg: snapshot.data?.weightKg ?? 60,
          clock: widget.clock,
        );
      },
    );
  }
}
