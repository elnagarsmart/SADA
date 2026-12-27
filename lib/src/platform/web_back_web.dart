import 'dart:js_interop';

// Browser history, wired to the app's own stack: a page inside the app gets a
// history entry, so the browser (or a phone's swipe-back) walks back through
// the app instead of leaving the site.

@JS('window')
external JSObject get _window;

extension type _History(JSObject _) implements JSObject {
  external void pushState(JSAny? data, String unused, String? url);
  external void replaceState(JSAny? data, String unused, String? url);
  external void back();
}

extension type _Win(JSObject _) implements JSObject {
  external _History get history;
  external void addEventListener(String type, JSFunction handler);
}

_Win get _win => _Win(_window);

bool get webBackSupported => true;

bool _ignoreNextPop = false;

void webBackInit(void Function() onSystemBack) {
  try {
    _win.history.replaceState(null, '', null);
    _win.addEventListener(
      'popstate',
      ((JSAny? _) {
        if (_ignoreNextPop) {
          _ignoreNextPop = false;
          return;
        }
        onSystemBack();
      }).toJS,
    );
  } catch (_) {
    // A browser that refuses history still works, it just cannot walk back.
  }
}

/// A screen was pushed: give it its own history entry.
void webBackPushed() {
  try {
    _win.history.pushState(null, '', null);
  } catch (_) {}
}

/// The app popped a screen itself: drop the matching history entry without
/// letting that arrive back as another back press.
void webBackPopped() {
  try {
    _ignoreNextPop = true;
    _win.history.back();
  } catch (_) {
    _ignoreNextPop = false;
  }
}
