/// Build-time configuration. Values come from --dart-define so no secret ever
/// lives in the repository. Only the publishable (anon) key is ever used here.
class AppConfig {
  const AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL',
      defaultValue: 'https://egdzitjhjtbloovqhxta.supabase.co');
  // A publishable client key, never a service-role key.
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY',
      defaultValue: 'sb_publishable__Q7UbyM9lTWJAy6bI3b46Q_N004JP-C');
  static const String audioBucket = 'sada-audio';

  /// `AUDIO_STORAGE=supabase` falls back to the old bucket; anything else uses
  /// the Backblaze B2 function.
  static const String _audioStorage = String.fromEnvironment('AUDIO_STORAGE', defaultValue: 'b2');

  static bool get audioOnB2 => _audioStorage != 'supabase';

  static String get uploadFunctionUrl => '$supabaseUrl/functions/v1/sada-upload-url';
  static const String coversBucket = 'sada-covers';

  /// Bumped by hand so a deployed bundle can be identified from the outside.
  static const String buildTag = 'sada-build-r8';

  /// The version this build reports, and the file the update check reads.
  /// Both come from --dart-define so the CI passes the pubspec version through.
  static const String appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');
  static const String releaseBaseUrl = String.fromEnvironment(
      'RELEASE_BASE_URL',
      defaultValue: 'https://sada-soot-alnagarsmartsystem-8350.vercel.app');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
