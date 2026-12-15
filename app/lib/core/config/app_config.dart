abstract final class AppConfig {
  /// Local Supabase defaults (see `supabase/config.jsonc`).
  ///
  /// Override for a cloud project with:
  /// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'http://127.0.0.1:54421',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH',
  );

  /// Shows the Google sign-in button once the Google provider is enabled in
  /// Supabase and the app is rebuilt with `--dart-define=GOOGLE_OAUTH_ENABLED=true`.
  static const bool googleOAuthEnabled = bool.fromEnvironment(
    'GOOGLE_OAUTH_ENABLED',
    defaultValue: false,
  );

  /// Where Supabase sends the user back after Google OAuth or a password reset
  /// link. Defaults to the live app URL; override for local OAuth testing with
  /// `--dart-define=OAUTH_REDIRECT_URL=http://127.0.0.1:3000/`.
  static const String authRedirectUrl = String.fromEnvironment(
    'OAUTH_REDIRECT_URL',
    defaultValue: 'https://kaloriku.my.id/app/',
  );
}
