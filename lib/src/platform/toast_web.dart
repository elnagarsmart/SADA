Future<void> showToast({required String title, required String body}) async {
  // The browser has no notification surface here; the in-app banner covers it.
}

/// The browser has no background notification here.
Future<void> ensureNotificationPermission() async {}
