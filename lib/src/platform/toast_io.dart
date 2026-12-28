import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

bool _ready = false;
bool _failed = false;

/// Asks the system for permission and prepares the channel. Safe to call more
/// than once; a platform that refuses leaves the in-app banner as the only
/// channel instead of breaking the app.
Future<void> _prepare() async {
  if (_ready || _failed) return;
  try {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings();
    const windows = WindowsInitializationSettings(
      appName: 'صدى',
      appUserModelId: 'com.elnagarsmart.sada',
      guid: '9c1d4a2e-5b6f-4c07-8a3d-2f0e7b1c6d94',
    );
    await _plugin.initialize(
      const InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
        windows: windows,
      ),
    );
    if (Platform.isAndroid) {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
    _ready = true;
  } catch (_) {
    _failed = true;
  }
}

/// Asks the system for the notification permission now, at the moment someone
/// turns notifications on, instead of at the moment the first share arrives
/// (which may be while the app is closed, where nobody can be asked).
Future<void> ensureNotificationPermission() => _prepare();

/// Shows a share in the system's own notification surface.
Future<void> showToast({required String title, required String body}) async {
  await _prepare();
  if (!_ready) return;
  try {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'sada_shares',
        'المشاركات',
        channelDescription: 'إشعار لما حد يشاركك تسجيل',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
      windows: WindowsNotificationDetails(),
    );
    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      details,
    );
  } catch (_) {
    // The in-app banner already told them.
  }
}
