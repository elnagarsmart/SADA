import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'device_kind.dart';

@JS('navigator')
external JSObject get _navigator;

/// iPhone and iPad from the user agent, Android from the user agent, and
/// everything else with a real desktop browser is a desktop. iPadOS 13 and
/// later report themselves as a Mac, so a "Mac" with a touch screen is an iPad.
SadaDevice detectDevice() {
  try {
    final String ua = (_navigator.getProperty<JSString?>('userAgent'.toJS)?.toDart ?? '')
        .toLowerCase();
    final int touch =
        _navigator.getProperty<JSNumber?>('maxTouchPoints'.toJS)?.toDartInt ?? 0;
    if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod')) {
      return SadaDevice.ios;
    }
    if (ua.contains('android')) return SadaDevice.android;
    if (ua.contains('macintosh') && touch > 1) return SadaDevice.ios;
    if (ua.contains('windows') ||
        ua.contains('macintosh') ||
        ua.contains('linux') ||
        ua.contains('cros')) {
      return SadaDevice.desktop;
    }
    return SadaDevice.unknown;
  } catch (_) {
    return SadaDevice.unknown;
  }
}
