import 'package:local_auth/local_auth.dart';

/// Fingerprint, face or Windows Hello, whichever the device offers. Every call
/// is wrapped: a device without an enrolled print reports "not available"
/// instead of throwing at the lock screen.
Future<bool> biometricsSupported() async {
  try {
    final auth = LocalAuthentication();
    final canCheck = await auth.canCheckBiometrics;
    final supported = await auth.isDeviceSupported();
    return supported && canCheck;
  } catch (_) {
    return false;
  }
}

/// The native prompt belongs to the device, not to one account, so the app's own
/// per-account switch decides whether it is enrolled.
Future<bool> biometricsEnrolled(String userId) async => true;

Future<bool> biometricsPrompt(String reason, {String userId = ''}) async {
  try {
    final auth = LocalAuthentication();
    return await auth.authenticate(
      localizedReason: reason,
      options: const AuthenticationOptions(
        biometricOnly: true,
        stickyAuth: true,
        useErrorDialogs: true,
      ),
    );
  } catch (_) {
    return false;
  }
}

Future<void> biometricsForget(String userId) async {}

Future<bool> isIosWeb() async => false;

Future<bool> isInstalledWeb() async => true;
