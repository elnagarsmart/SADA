import 'web_back_stub.dart' if (dart.library.js_interop) 'web_back_web.dart' as impl;

bool get webBackSupported => impl.webBackSupported;

/// On the web, the browser's back button is wired to the app's own screens.
void webBackInit(void Function() onSystemBack) => impl.webBackInit(onSystemBack);

void webBackPushed() => impl.webBackPushed();

void webBackPopped() => impl.webBackPopped();
