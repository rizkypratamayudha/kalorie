abstract final class AppConfig {
  /// Production Supabase Cloud project (kaloriku.my.id).
  ///
  /// These values are public by design (the publishable key ships in the web
  /// bundle). Override for local development with:
  /// `--dart-define=SUPABASE_URL=http://127.0.0.1:54421`
  /// `--dart-define=SUPABASE_PUBLISHABLE_KEY=<local publishable key>`
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xdzfklzcfqfclbhovmne.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_v2JvArJ2DLzXBiQqZVs51Q_Rn6utZJ3',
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
