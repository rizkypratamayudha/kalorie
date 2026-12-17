import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/auth/auth_repository.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../legal/legal_content.dart';
import '../../legal/legal_page.dart';

enum AuthMode { signIn, signUp }

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  AuthMode _mode = AuthMode.signIn;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) {
      return;
    }

    setState(() {
      _error = null;
      _info = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _loading = true);

    try {
      final repository = ref.read(authRepositoryProvider);
      final email = _emailController.text.trim();
      final password = _passwordController.text;

      if (_mode == AuthMode.signIn) {
        await repository.signIn(email: email, password: password);
      } else {
        final result = await repository.signUp(
          email: email,
          password: password,
        );
        if (mounted && result.needsEmailConfirmation) {
          setState(() => _info = 'Akun dibuat. Cek email untuk mengonfirmasi.');
        }
      }
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() => _error = failure.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_loading) {
      return;
    }
    setState(() {
      _error = null;
      _info = null;
      _loading = true;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() => _error = failure.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openForgotPasswordDialog() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        repository: ref.read(authRepositoryProvider),
        initialEmail: _emailController.text.trim(),
      ),
    );
    if (!mounted || email == null) {
      return;
    }
    setState(() {
      _error = null;
      _info =
          'Link reset password sudah dikirim ke $email. Cek kotak masukmu.';
    });
  }

  void _onModeChanged(Set<AuthMode> selection) {
    if (_loading) {
      return;
    }
    setState(() {
      _mode = selection.first;
      _error = null;
      _info = null;
    });
    _formKey.currentState?.reset();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) {
      return 'Email wajib diisi.';
    }
    final pattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!pattern.hasMatch(email)) {
      return 'Format email tidak valid.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Password wajib diisi.';
    }
    if (password.length < 6) {
      return 'Password minimal 6 karakter.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final isSignIn = _mode == AuthMode.signIn;
    final googleEnabled = ref.watch(googleOAuthEnabledProvider);

    return Scaffold(
      key: const Key('login-page'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: NeoSurface(
                borderColor: palette.borderStrong,
                borderWidth: AppBorderWidth.regular,
                shadowOffset: AppElevation.lg,
                radius: AppRadius.lg,
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: NeoSurface(
                            backgroundColor: palette.primary,
                            borderColor: palette.borderStrong,
                            borderWidth: AppBorderWidth.regular,
                            shadowOffset: 3,
                            radius: AppRadius.lg,
                            padding: const EdgeInsets.all(14),
                            child: Icon(
                              Icons.local_fire_department_rounded,
                              size: 32,
                              color: palette.onPrimary,
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Kaloriku',
                        textAlign: TextAlign.center,
                        style: textTheme.displaySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Catat kalori makanan Indonesia tanpa ribet.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      SegmentedButton<AuthMode>(
                        segments: const [
                          ButtonSegment(
                            value: AuthMode.signIn,
                            label: Text('Masuk'),
                          ),
                          ButtonSegment(
                            value: AuthMode.signUp,
                            label: Text('Daftar'),
                          ),
                        ],
                        selected: {_mode},
                        showSelectedIcon: false,
                        onSelectionChanged: _onModeChanged,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        key: const Key('login-email'),
                        controller: _emailController,
                        enabled: !_loading,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          hintText: 'nama@email.com',
                          border: OutlineInputBorder(),
                        ),
                        validator: _validateEmail,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        key: const Key('login-password'),
                        controller: _passwordController,
                        enabled: !_loading,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        autofillHints: [
                          isSignIn
                              ? AutofillHints.password
                              : AutofillHints.newPassword,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            tooltip: _obscurePassword
                                ? 'Tampilkan password'
                                : 'Sembunyikan password',
                          ),
                        ),
                        validator: _validatePassword,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      if (isSignIn)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            key: const Key('login-forgot-password'),
                            onPressed: _loading
                                ? null
                                : _openForgotPasswordDialog,
                            child: const Text('Lupa password?'),
                          ),
                        ),
                      if (_error != null)
                        _MessageBox(message: _error!, color: palette.danger),
                      if (_info != null)
                        _MessageBox(message: _info!, color: palette.success),
                      const SizedBox(height: AppSpacing.lg),
                        NeoPressable(
                          enabled: !_loading,
                          pressDepth: 2,
                          child: Container(
                            height: 50,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: !_loading
                                  ? [
                                      BoxShadow(
                                        color: palette.shadow,
                                        offset: const Offset(3, 3),
                                        blurRadius: 0,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: FilledButton(
                              key: const Key('login-submit'),
                              onPressed: _loading ? null : _submit,
                              child: _loading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: palette.onPrimary,
                                      ),
                                    )
                                  : Text(isSignIn ? 'Masuk' : 'Daftar'),
                            ),
                          ),
                        ),
                        if (googleEnabled) ...[
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                ),
                                child: Text(
                                  'atau',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          NeoPressable(
                            enabled: !_loading,
                            pressDepth: 1.5,
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: !_loading
                                    ? [
                                        BoxShadow(
                                          color: palette.shadow,
                                          offset: const Offset(2, 2),
                                          blurRadius: 0,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: OutlinedButton(
                                key: const Key('login-google'),
                                onPressed: _loading ? null : _signInWithGoogle,
                                child: const Text('Lanjut dengan Google'),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Dengan melanjutkan, kamu menyetujui ',
                              style: textTheme.bodySmall,
                            ),
                            _LegalTextLink(
                              key: const Key('login-terms-link'),
                              label: 'Ketentuan Layanan',
                              onTap: () => _openLegal(
                                context,
                                '/legal/terms',
                                legalTermsDocument,
                              ),
                            ),
                            Text(' dan ', style: textTheme.bodySmall),
                            _LegalTextLink(
                              key: const Key('login-privacy-link'),
                              label: 'Kebijakan Privasi',
                              onTap: () => _openLegal(
                                context,
                                '/legal/privacy',
                                legalPrivacyDocument,
                              ),
                            ),
                            Text('.', style: textTheme.bodySmall),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _openLegal(BuildContext context, String route, LegalDocument document) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    router.push(route);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LegalPage(document: document)),
  );
}

class _LegalTextLink extends StatelessWidget {
  const _LegalTextLink({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style =
        Theme.of(context).textTheme.bodySmall?.copyWith(
          color: palette.primaryText,
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
          decorationColor: palette.primaryText,
          decorationThickness: 1.5,
        ) ??
        TextStyle(color: palette.primaryText);

    return Semantics(
      link: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Text(label, style: style),
        ),
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({
    required this.repository,
    this.initialEmail,
  });

  final AuthRepository repository;
  final String? initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) {
      return 'Email wajib diisi.';
    }
    final pattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!pattern.hasMatch(email)) {
      return 'Format email tidak valid.';
    }
    return null;
  }

  Future<void> _send() async {
    if (_sending) {
      return;
    }
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _sending = true);
    try {
      final email = _emailController.text.trim();
      await widget.repository.sendPasswordResetEmail(email: email);
      if (mounted) {
        Navigator.of(context).pop(email);
      }
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() => _error = failure.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: const Text('Lupa password?'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Masukkan email akunmu. Kami akan mengirim link untuk mengatur '
              'ulang password.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              key: const Key('forgot-email'),
              controller: _emailController,
              enabled: !_sending,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'nama@email.com',
                border: OutlineInputBorder(),
              ),
              validator: _validateEmail,
              onFieldSubmitted: (_) => _send(),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  _error!,
                  style: textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('forgot-cancel'),
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('forgot-submit'),
          onPressed: _sending ? null : _send,
          child: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Kirim link'),
        ),
      ],
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message, required this.color});

  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color),
      ),
    );
  }
}
