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

Future<bool> biometricsPrompt(String reason) async {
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
