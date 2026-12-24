/// System-level notification: the Android notification shade, the Windows
/// toast. On the web there is no such surface, so it is a no-op there and the
/// in-app banner is what a person sees.
export 'toast_web.dart' if (dart.library.io) 'toast_io.dart';
