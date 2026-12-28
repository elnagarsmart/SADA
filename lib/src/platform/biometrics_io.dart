import 'package:flutter/services.dart' show PlatformException;
import 'package:local_auth/local_auth.dart';

import 'biometric_status.dart';

/// The last thing the device said when biometrics failed. The profile screen
/// shows it, so a broken fingerprint is a sentence we can act on instead of a
/// silent "جرب تاني".
String biometricsLastError = '';

/// What this device can do, asked directly instead of inferred from a failure.
/// The profile screen prints it under the switch, so a broken fingerprint is
/// visible without opening the phone's settings.
Future<BiometricStatus> biometricsStatus() async {
  try {
    final auth = LocalAuthentication();
    final deviceSupported = await auth.isDeviceSupported();
    final canCheck = await auth.canCheckBiometrics;
    final types = await auth.getAvailableBiometrics();
    return BiometricStatus(
      deviceSupported: deviceSupported,
      canCheck: canCheck,
      types: types.map((type) => type.name).toList(),
    );
  } on PlatformException catch (error) {
    biometricsLastError = error.code;
    return BiometricStatus(
      deviceSupported: false,
      canCheck: false,
      types: const <String>[],
      error: error.code,
    );
  } catch (error) {
    biometricsLastError = error.toString();
    return BiometricStatus(
      deviceSupported: false,
      canCheck: false,
      types: const <String>[],
      error: error.toString(),
    );
  }
}

/// Fingerprint, face or Windows Hello, whichever the device offers. Every call
/// is wrapped: a device without an enrolled print reports "not available"
/// instead of throwing at the lock screen.
Future<bool> biometricsSupported() async {
  try {
    final auth = LocalAuthentication();
    final canCheck = await auth.canCheckBiometrics;
    final supported = await auth.isDeviceSupported();
    return supported && canCheck;
  } on PlatformException catch (error) {
    biometricsLastError = error.code;
    return false;
  } catch (error) {
    biometricsLastError = error.toString();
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
  } on PlatformException catch (error) {
    biometricsLastError = error.code;
    return false;
  } catch (error) {
    biometricsLastError = error.toString();
    return false;
  }
}

Future<void> biometricsForget(String userId) async {}

Future<bool> isIosWeb() async => false;

Future<bool> isInstalledWeb() async => true;
