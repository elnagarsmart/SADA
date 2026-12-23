import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'reload_web.dart' if (dart.library.html) 'reload_web_web.dart' as reload;

/// Opens a link, and on web reloads the page instead when the "update" is the
/// same app served fresh.
Future<void> openUpdateLink(String url, {bool reloadInstead = false}) async {
  if (reloadInstead && kIsWeb) {
    reload.reloadPage();
    return;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
