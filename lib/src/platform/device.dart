/// Reads the browser's own idea of the device. The native builds never ask.
export 'device_kind.dart';
export 'device_io.dart' if (dart.library.js_interop) 'device_web.dart';
