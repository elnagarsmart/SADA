import 'package:flutter/widgets.dart';

import '../platform/web_back.dart';

/// Keeps the browser's history in step with the app's screens on the web, so
/// back goes home inside the app instead of leaving it.
class SadaNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) webBackPushed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    webBackPopped();
  }
}
