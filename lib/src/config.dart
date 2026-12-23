/// Build-time configuration. Values come from --dart-define so no secret ever
/// lives in the repository. Only the publishable (anon) key is ever used here.
class AppConfig {
  const AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String audioBucket = 'sada-audio';
  static const String coversBucket = 'sada-covers';

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
