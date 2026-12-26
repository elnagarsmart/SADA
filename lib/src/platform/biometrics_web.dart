/// The browser build has no device biometrics to ask for, so the lock screen
/// and its setting simply stay out of the way there.
Future<bool> biometricsSupported() async => false;

Future<bool> biometricsPrompt(String reason) async => false;
