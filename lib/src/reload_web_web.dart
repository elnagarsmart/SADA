// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

/// Web: a fresh build is picked up by reloading the page.
void reloadPage() {
  html.window.location.reload();
}
