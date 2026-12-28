import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('sada/system');

/// True when Android already lets SADA run its periodic check in the
/// background. Always true off Android, where the question does not exist.
Future<bool> backgroundAllowed() async {
  if (!Platform.isAndroid) return true;
  try {
    return await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
  } catch (_) {
    return false;
  }
}

/// Opens the system's own "allow this app to work in the background" question.
/// Returns false when the device has no such screen, so the caller can say so
/// instead of leaving a dead button.
Future<bool> requestBackgroundAllowed() async {
  if (!Platform.isAndroid) return true;
  try {
    return await _channel.invokeMethod<bool>('requestIgnoreBatteryOptimizations') ?? false;
  } catch (_) {
    return false;
  }
}
