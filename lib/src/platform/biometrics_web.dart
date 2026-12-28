import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'biometric_status.dart';

/// Mirrors the Android implementation so one import serves both: the browser
/// records why its authenticator refused instead of failing silently.
String biometricsLastError = '';

/// The browser's own Face ID / Touch ID / Windows Hello, through the small
/// WebAuthn bridge in web/index.html. It unlocks the session already stored on
/// this device; the password stays the way back in when no authenticator is
/// enrolled or the prompt is dismissed.
@JS('sadaWebAuthn')
external JSObject? get _bridge;

Future<JSAny?> _call(String method, [String? argument]) async {
  final bridge = _bridge;
  if (bridge == null) return null;
  try {
    final JSAny? result = argument == null
        ? bridge.callMethod<JSAny?>(method.toJS)
        : bridge.callMethod<JSAny?>(method.toJS, argument.toJS);
    if (result.isA<JSPromise>()) {
      return await (result as JSPromise).toDart;
    }
    return result;
  } catch (_) {
    return null;
  }
}

bool _yes(JSAny? value) {
  try {
    return value?.dartify() == true;
  } catch (_) {
    return false;
  }
}

Future<bool> biometricsSupported() async => _yes(await _call('available'));

/// The browser's authenticator, described the same way the phone is.
Future<BiometricStatus> biometricsStatus() async {
  final available = _yes(await _call('available'));
  if (!available) {
    return const BiometricStatus(
      deviceSupported: false,
      canCheck: false,
      types: <String>[],
      error: 'no_authenticator',
    );
  }
  return const BiometricStatus(
    deviceSupported: true,
    canCheck: true,
    types: <String>['platform'],
  );
}

Future<bool> biometricsEnrolled(String userId) async =>
    userId.isNotEmpty && _yes(await _call('enrolled', userId));

/// Asks the browser for the platform authenticator. The first time it registers
/// this account on this device; after that it only verifies.
Future<bool> biometricsPrompt(String reason, {String userId = ''}) async {
  if (userId.isEmpty) return false;
  final enrolled = await biometricsEnrolled(userId);
  return _yes(await _call(enrolled ? 'assert' : 'register', userId));
}

Future<void> biometricsForget(String userId) async {
  if (userId.isNotEmpty) await _call('forget', userId);
}

/// True on iPhone and iPad, where installing means Safari's share sheet.
Future<bool> isIosWeb() async => _yes(await _call('isIos'));

/// True when the page is already running from the home screen.
Future<bool> isInstalledWeb() async => _yes(await _call('isStandalone'));
